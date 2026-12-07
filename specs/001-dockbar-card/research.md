# Phase 0 Research: dockbar

All decisions below were checked against the installed system: Quickshell 0.3.2, Docker 29.10.1,
Compose 5.8.1, Hyprland, Omarchy theme state files. Where an assumption could not be verified, it is
marked.

## R1. Stack discovery and grouping

**Decision**: Discover stacks by grouping containers by the Compose project label
`com.docker.compose.project`, and augment the group with `docker compose ls -a --format json`
to learn project names and config-file paths.

- Container labels come from a targeted `docker inspect`, not from the comma-joined `Labels`
  string in `docker ps`, because label values may contain commas.
- `_` has no label, so it is ignored.
- A stack whose compose file has disappeared still appears from its containers; `ConfigFiles` is
  either missing or points to a path that no longer exists. The row remains actionable.

**Rationale**: `docker compose ls` alone omits projects whose files are gone in some versions, and
cannot describe partial states. Label grouping always reflects live containers, which is what the
row counts must show.

**Alternatives considered**: `docker compose ls` only (fails the missing-file and partial-state
cases); deriving stacks from image names (invented and wrong).

## R2. Stack action semantics and fallback

**Decision**: `startStack`/`stopStack` first try `docker compose -p <project> start|stop`. If the
process fails specifically because the Compose project/configuration cannot be resolved, fall back
to per-container start/stop for containers matching that project label, using the container IDs
already known from the last refresh.

- `compose start` starts only existing stopped service containers; `compose stop` stops only running
  ones, which matches "start remaining / stop running".
- Fallback is not retried, not broadcast, and never escalates to create/recreate. It issues only
  `docker start`/`docker stop` on known IDs.
- If the fallback also fails, the row shows the original Compose error, annotated as a fallback
  failure. No partial success is reported as full success.

**Rationale**: Matches the clarified spec and keeps the stack concept working after files move.

**Alternatives considered**: label-only always (loses Compose ordering/behavior); Compose-only
(breaks the missing-file case in FR-010).

## R3. Docker access and command surface

**Decision**: Docker CLI with JSON output only.

| Purpose | Invocation |
|---|---|
| Containers | `docker ps -a --format '{{json .}}'` |
| Container detail (labels/image/mounts/networks) | `docker inspect <id...>` (whole JSON output) |
| Images | `docker images --format '{{json .}}'` |
| Networks | `docker network ls --format '{{json .}}'` |
| Volumes | `docker volume ls --format '{{json .}}'` |
| Stacks | `docker compose ls -a --format json` |
| Events | `docker events --format '{{json .}}'` |
| Health probe | `docker info` (used only to classify failures) |
| Start / stop | `docker start|stop <id>`, `docker compose -p <project> start|stop` |
| Hyprland appearance | `hyprctl -j getoption <option>` |

Verified JSON shapes:

- `docker images` includes `Containers` (count of containers using the image, `-1` when unknown),
  `Repository`, `Tag`, `ID`, `Size`, `CreatedAt`.
- `docker network ls` has **no** attached-container count; it must be derived from container
  inspection.
- `docker volume ls` has `Links`/`Status` but they are `N/A` here; in-use must be derived from
  container `Mounts`.
- `docker ps --format '{{json .}}'` includes `State`, `Status`, `RunningFor`, `Ports`, `Networks`,
  but `Mounts` is **truncated with an ellipsis**. Never parse `Mounts` from `docker ps`.

**Rationale**: One access path, already allowlisted, with no client library (Principle IX).

**Alternatives considered**: direct Unix-socket HTTP (reimplements the allowlist and adds code);
Docker SDK (new dependency, forbidden).

## R4. In-use indicators and attached counts

**Decision**: Derive references from a single batch `docker inspect` of all container IDs, once per
full refresh:

- **Image in-use**: prefer `docker images`' `Containers > 0`; cross-check against container
  `.Image` SHA when the count is missing or `-1`.
- **Volume in-use**: container `.Mounts[].Name` where `.Mounts[].Type == "volume"`.
- **Network attached count**: number of container `NetworkSettings.Networks` keys equal to the
  network name (plus the implicit `bridge`/`host`, which are shown as-is).

Batch inspect is chunked at 100 IDs per invocation to stay well under ARG_MAX. Targeted refresh
inspects only affected IDs.

**Rationale**: Accurate for stopped containers (the spec's "in use" definition) and cheap for the
target scale. No filesystem scan, no `docker system df`.

**Alternatives considered**: `docker system df -v` (allowed but heavier and less precise for
per-resource references); `docker ps` `Mounts` (truncated, unusable).

## R5. Refresh strategy and event filtering

**Decision**: Start `docker events --format '{{json .}}'`, then run a full refresh. Accumulate
affected actor IDs and debounce 300 ms into a targeted refresh.

- Ignore `exec_create`, `exec_start`, `exec_die`, and `health_status` actions: healthchecks produce
  a continuous stream of exec events on a real system (observed), and refreshing on them would run
  processes constantly.
- Handle `start`, `stop`, `die`, `kill`, `pause`, `unpause`, `destroy`, `create`, `rename`,
  `update` for containers; `create`, `destroy`, `tag`, `untag` for images; `create`, `destroy`,
  `connect`, `disconnect` for networks; `create`, `destroy`, `mount`, `unmount` for volumes.
- Unknown events fall back to a full refresh at most once per debounce window.
- If the event stream exits, reconnect with exponential backoff (1 s → 30 s cap), and run a full
  refresh on every successful reconnect to close the gap.
- Slow reconciliation (30 s) runs solely as a safety net when the stream is unhealthy. Because the
  card is always visible, it is never tied to focus or visibility; it is stopped while the event
  stream is healthy.

**Rationale**: Principle VI and FR-022/FR-024. The healthcheck observation is the specific reason
naive event handling would be a CPU bug.

**Alternatives considered**: fixed polling (forbidden as primary); refresh on every event (health
noise, process churn).

## R6. JSON parsing and list updates

**Decision**:

- Line-delimited JSON (`ps`, `images`, `network ls`, `volume ls`, `events`) → one shared
  `SplitParser { splitMarker: "\n" }` per process, `JSON.parse` per line, tolerate malformed lines
  by counting and dropping them.
- Whole-output JSON (`compose ls`, `inspect`, `hyprctl`) → `StdioCollector { waitForEnd: true }`
  then `JSON.parse`.
- Models are QML `ListModel`s updated by stable key (`container.id`, `image.id`, `network.id`,
  `volume.name`, `stack.name`) using `set()` for existing rows, `append` at the sorted position for
  new rows, and `remove()` for missing rows. Never `clear()` on refresh.

**Rationale**: Avoids full-list flicker and preserves selection/focus while events stream in.

**Alternatives considered**: rebuild the model each time (flicker, focus loss); JS arrays bound to
delegates (no stable row identity).

## R7. Action execution model

**Decision**: Four explicit mutating methods — `startContainer(id)`, `stopContainer(id)`,
`startStack(project)`, `stopStack(project)` — backed by a frozen builder map. There is no generic
`runAction`, verb parameter, or inferred action. Actions are serialized through one action queue and
one `Process`, with a 15 s timeout.

- The UI chooses the method from the authoritative FR-006 state table; the service re-checks that
  the method is permitted for the target's current state and rejects a mismatch before spawning.
- Identifiers validated: non-empty, no leading `-`, container IDs `^[a-zA-Z0-9][a-zA-Z0-9_.-]*$`,
  project names `^[a-zA-Z0-9][a-zA-Z0-9_.-]*$`. Invalid → fail closed with a visible error.
- Queue depth is bounded; duplicate requests for the same target are coalesced.
- On exit, reconcile by re-reading the affected object rather than trusting the request.

**Rationale**: Principle I's "single choke point" and the spec's pending/error behavior. Four named
methods make the mutation surface directly auditable and remove any path that could carry an
unlisted verb. Serializing keeps one Process; typical start/stop returns quickly enough that queuing
is not user-visible in practice.

**Alternatives considered**: generic `runAction(kind, id)` (wider surface, verb is data, rejected by
the owner); one Process per row (more concurrency, more state); optimistic UI (contradicts FR-023 and
the exit-immediately edge case).

## R8. Icon approach

**Decision**: Draw the start (triangle) and stop (square) glyphs with QML primitives
(`Shape`/`Canvas` or a pair of rotated/rounded `Rectangle`s), colored by the two fixed semantic
tokens. Status uses `StatusDot` plus a text label.

**Rationale**: No Nerd Font dependency, no missing-glyph tofu, crisp at any scale factor, and
trivially recolorable from Theme. SVG would need an image provider and recoloring work.

**Alternatives considered**: Nerd Font glyphs (font may be absent; tofu risk); bundled SVG
(asset + recoloring cost).

## R9. Theme sources, authority, and live detection

**Decision**:

- **Colors**: `~/.local/state/omarchy/current/theme/colors.toml` (verified live path). If absent,
  fall back to `~/.config/omarchy/current/theme/colors.toml` (older layout). Parse the flat
  `key = "#hex"` lines; no TOML library.
- **Corner radius**: `hyprctl -j getoption decoration:rounding` (`int`).
- **Opacity**: `hyprctl -j getoption decoration:active_opacity` (`float`, default 1.0).
- **Blur**: `hyprctl -j getoption decoration:blur:enabled` (`bool`) plus `size`/`passes` for
  diagnostics. Hyprland applies blur to the card's layer surface when a layer rule matches the
  `dockbar` namespace (`layerrule = blur, dockbar`); that rule is a documented one-line Hyprland
  configuration item, not a runtime mutation by the card. The card does not import Quickshell's
  private background-effect module, because a private import would make the whole card fail to load
  on a different Quickshell build. The card does not substitute a different alpha when blur is
  unavailable: the one live opacity value is used as read.
- **Update detection**: `FileView { watchChanges: true }` on `colors.toml` **and** on
  `~/.local/state/omarchy/current/theme.generation` (rewritten on every theme apply), plus
  `Hyprland.rawEvent` with `event.name === "configreloaded"` to re-query `hyprctl`. Theme apply runs
  a Hyprland reload, so this is the primary reliable trigger. A 30 s re-read runs only while file
  watching is unavailable or unhealthy, as a documented fallback.
- **No hardcoded palette.** If theme data is unreadable, use Qt's `SystemPalette` (window /
  windowText), log once, and still render. The sibling cards' hardcoded Tokyo Night fallback is
  deliberately not copied, because Principle III forbids it.

**Rationale**: Matches verified Omarchy behavior and the clarified decision (theme files + hyprctl,
watched, not polled). `theme.generation` is the cheapest reliable change signal.

**Alternatives considered**: 2 s polling (sibling cards do this; forbidden as the primary path by
FR-020); parsing Omarchy-generated GTK/Alacritty colors (indirect, may lag); reading
`~/.config/omarchy/current` (does not exist on this release).

**Open risk**: `FileView.watchChanges` may not fire when the generated theme directory is replaced
rather than rewritten. The `configreloaded` trigger and the 30 s watch-unhealthy fallback cover this;
verify during implementation.

## R10. Card window, placement, and input

**Decision**:

- `shell.qml` is a `Scope` containing `Settings`, `Theme`, `DockerService`, and one `DockerCard`.
  There is no `IpcHandler`, no show/hide/toggle method, and no keybinding.
- `DockerCard.qml` is a `PanelWindow` with `WlrLayershell.namespace: "dockbar"`, layer `Bottom`,
  `exclusiveZone: 0`, anchored to the configured corner (default bottom-right) with configured
  margins, and sized from configured width/height.
- The target screen is resolved once at startup from `Settings.screenName` against
  `Quickshell.screens`; an empty value means the primary screen. It is re-resolved only after a
  monitor change. Focus and pointer position never change placement.
- The window requests keyboard focus only when the search field is activated; it does not take focus
  at startup and releases it when the search field is unfocused. Pointer input outside the card
  bounds passes through. No full-screen input-capturing surface is created.
- The card is created once at shell start and lives for the lifetime of the configuration. There is
  no dismissal path and no window that can be closed.

**Rationale**: Principle X and FR-031–FR-033. Verified APIs (`PanelWindow`,
`WlrLayershell.namespace/layer/exclusiveZone`, `Quickshell.screens`). With no focus-dependent
visibility, the service and event stream never pause.

**Alternatives considered**: popup/toggle (rejected by spec); focused-monitor placement (rejected:
placement is fixed); a separate `qs -c` instance per monitor (duplicate services, violates single
owner).

## R11. Scaling and multi-monitor

**Decision**: Size in logical pixels; let Qt/Quickshell apply `devicePixelRatio`. No manual scale
math. Font sizes derive relative to Qt's system font point size (`Qt.application.font.pointSize`),
honoring system font scaling. The card is created once and re-anchored only when the
configured screen is re-resolved after a monitor change. Verify at 100/150/200%.

**Rationale**: Avoids double-scaling bugs and satisfies FR-034/SC-014.

## R12. Settings and fixture mode

**Decision**:

- `Settings.qml` uses the sibling pattern: `FileView` + `JsonAdapter`, `settings.json` git-ignored,
  `settings.example.json` committed. Fields: `screenName`, `anchor`, `marginX`, `marginY`, `width`,
  `height`. Missing file writes defaults once. Anchors are the four monitor corners.
- `MOCK_DOCKER=1` (read via `Quickshell.env`) switches `DockerService` to a fixture driver:
  load `fixtures/<scenario>/*.json` through the same parsers, simulate 300 ms command latency and
  event emission, and mutate in-memory state on start/stop so pending → success can be observed.
  Scenarios: `populated`, `empty`, `malformed`, `delayed`, `daemon-down`, `permission-denied`,
  `generic`.
  `fixtures/populated/events.json` provides a scripted event stream.
- Fixture mode must be impossible to confuse with live data: the card shows a persistent "MOCK"
  badge while fixture mode is active.

**Rationale**: Principle VIII; lets UI work proceed without Docker and makes failure states
reachable on demand.

## R13. Command allowlist enforcement

**Decision**: The allowlist is a frozen JS object in `DockerService`:

```js
const ALLOW = {
  startContainer: id => ["docker", "start", id],
  stopContainer:  id => ["docker", "stop", id],
  startStack:     p  => ["docker", "compose", "-p", p, "start"],
  stopStack:      p  => ["docker", "compose", "-p", p, "stop"],
  ps:      () => ["docker", "ps", "-a", "--format", "{{json .}}"],
  images:  () => ["docker", "images", "--format", "{{json .}}"],
  networks:() => ["docker", "network", "ls", "--format", "{{json .}}"],
  volumes: () => ["docker", "volume", "ls", "--format", "{{json .}}"],
  composeLs: () => ["docker", "compose", "ls", "-a", "--format", "json"],
  inspect: ids => ["docker", "inspect", ...ids],
  events:  () => ["docker", "events", "--format", "{{json .}}"],
  info:    () => ["docker", "info"]
};
```

`spawn(key, args)` looks up the key, builds argv, and assigns it to a `Process.command` array. There
is no string concatenation and no shell. The label fallback reuses `startContainer`/`stopContainer`
on known IDs. Nothing else in the codebase assigns `Process.command` for Docker.

**Rationale**: Directly auditable against the constitution's allowlist; a new mutation cannot exist
without a new builder entry.

## R14. Daemon-down and permission-denied classification

**Decision**: Classify from `docker info` exit code and stderr:

- exit 0 → available.
- stderr contains `permission denied` → `permissionDenied`.
- stderr contains `Cannot connect to the Docker daemon` or `Is the docker daemon running` →
  `daemonDown`.
- socket missing (`dial unix ...: connect: no such file or directory`) → `daemonDown`.
- anything else → `error` with the first line of stderr.
Re-probe at startup, after a failed action, and on stream exit; back off to 30 s while down.

**Rationale**: The two required states must be distinguishable (FR-027/FR-028), and the CLI already
emits these exact strings.

## R15. Concurrency, timeouts, and cleanup

**Decision**: Every `Process` has a 15 s watchdog; a timeout kills the process and produces a
row error. The event stream, reconciliation fallback, and debounce live for the lifetime of the shell
configuration, because the card is always visible. On stream failure: reconnect with backoff and run
a full refresh on success. On shutdown: no orphan processes (Quickshell owns them).
