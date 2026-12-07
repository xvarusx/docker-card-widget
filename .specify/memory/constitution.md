<!--
Sync Impact Report
==================
Version change: 1.1.0 → 2.0.0
Modified principles:
  - VII. Keyboard-First, Predictable Interaction — redefined for the passive
    always-visible desktop widget: keyboard focus is click-granted to the search
    field; while focused, Left/Right (or Ctrl+Tab) switch tabs; Escape returns focus
    to the desktop; no global keyboard navigation or keybind focuses the card;
    keyboard verification is scoped to this focused mode.
  - VIII. Mockable Docker Access and Documented Verification — focused-mode keyboard
    verification added to the manual verification scope.
Added sections:
  - Core Principles I–X (new: X. Plain Always-Visible Desktop Card)
  - Additional Constraints — Docker Command Allowlist expanded with image/network/volume
    listing, compose ls -a, and project-scoped compose start/stop/ps.
  - Focused keyboard mode behavior under Principle VII.
Removed sections: none
Deferred TODOs: none
-->

# dockbar Constitution

## Core Principles

### I. Safety First — Mutations Limited to Start and Stop (NON-NEGOTIABLE)

dockbar MAY ONLY start or stop containers and stacks. It MUST NEVER create, delete,
remove, prune, update, pull, build, push, exec, run, restart, kill, pause, commit, import,
load, save, tag, or edit anything. No code path — UI, service, script, test, or fixture —
may invoke a Docker command outside the allowlist in **Additional Constraints**.

- Every Docker invocation MUST be checked against one shared allowlist; there MUST be
  exactly one place that defines permitted commands.
- Commands MUST be executed as an argument vector, never through a shell string, so no
  user- or container-derived value can add verbs, flags, or pipelines.
- A request that does not match the allowlist MUST fail closed: the command is not run,
  the rejection is surfaced in the UI, and the failure is logged.
- Container and stack identifiers MUST be validated (non-empty, well-formed) before use.
- No retry logic, fallback, or convenience helper may escalate a permitted action into a
  broader one (e.g., `docker stop` MUST NOT fall back to `docker rm`).

Rationale: dockbar is a convenience surface for a system the user relies on. A single
misclassified command can destroy data or state that the widget was never authorized to
change. The blast radius is bounded by the allowlist, not by reviewer attention.

### II. Read-Only Everywhere Else

Images, networks, and volumes are display-only. dockbar MAY list and inspect them; it MUST
NOT alter, tag, prune, connect, disconnect, or remove them, and it MUST NOT expose any
affordance that implies otherwise.

- Destructive-looking controls MUST NOT be rendered, even disabled, for read-only
  resources.
- Container inspection MUST NOT be used to justify a mutation outside Principle I
  (e.g., copying an image reference or env var is display only).

Rationale: the widget's mental model is "start/stop what exists." Read-only resources make
that model legible; offering mutation there would silently widen the authority granted in
Principle I.

### III. Live Omarchy Theme Fidelity

All colors, transparency, opacity, and blur MUST come from the active Omarchy theme and
Hyprland configuration, resolved at runtime through Omarchy's live theme location
(`~/.local/state/omarchy/current/theme`). Opacity, transparency, and blur MUST be read
from Hyprland decoration settings through `hyprctl getoption`. Hardcoded colors MUST NOT
appear anywhere except the semantic action colors: green for start (play) and red for stop
(square).

- Theme values MUST be read from the live source of truth, not duplicated into the repo.
- Theme changes MUST apply without restarting the widget or Quickshell.
- A missing, partial, or unreadable theme MUST degrade to readable defaults from Qt's
  `SystemPalette`; it MUST NOT crash or render invisible text.
- Semantic green/red MUST remain distinguishable in context and MUST carry a non-color cue
  (icon shape and accessible label) so meaning does not rely on hue alone.

Rationale: a desktop widget that ignores the theme looks foreign on every machine and
breaks the user's visual environment. Restricting hardcoded color to two semantic actions
keeps theme fidelity enforceable by inspection.

### IV. Single Docker Service, One Responsibility per Component

All Docker CLI and socket access MUST go through exactly one service singleton. The UI
MUST NEVER shell out, read Docker state files, or construct Docker commands.

- QML components MUST stay small and own one responsibility each (e.g., container row,
  stack group, status badge, tab bar, empty/error state).
- The service singleton is the only owner of process spawning, command construction,
  allowlist enforcement, parsing, and state caching.
- Filesystem/CLI access outside that singleton MUST NOT exist; tests MAY substitute the
  service through its documented mock/fixture seam.
- All async I/O MUST use `Quickshell.Io` (`Process`, `SplitParser`) or an equivalent
  non-blocking mechanism. The UI thread MUST NEVER block, sleep, or wait on a subprocess.
- New state or behavior MUST be added to the owning component or the service, not
  duplicated across both.

Rationale: one choke point is what makes Principle I auditable and Principle V testable.
Scattered process calls cannot be governed by an allowlist in practice.

### V. Resilience Over Assumption

dockbar MUST handle, with a visible state and without crashing or freezing:

- Docker daemon unavailable or socket missing;
- permission denied on the Docker socket;
- empty lists (no containers, no stacks, no images/networks/volumes);
- slow, hung, or partially failing commands;
- malformed or unexpected JSON/CLI output.

- Every command MUST have a bounded timeout and a defined failure transition.
- Errors MUST be displayed in the card, with the failing operation named; they MUST NOT be
  swallowed into logs only.
- Failure of one section MUST NOT blank or disable unrelated sections.
- The UI MUST remain interactive while commands are in flight.

Rationale: Docker is frequently stopped, restarting, or permission-gated on a desktop.
Graceful, visible failure is the normal path, not an edge case.

### VI. Event-Driven With Near-Zero Idle Cost

State MUST be driven by `docker events` plus targeted refresh after each permitted action.
Aggressive polling MUST NOT be used as the primary mechanism.

- A bounded reconciliation poll is permitted only as a fallback when the event stream is
  unavailable, and MUST be documented and slow.
- The card is always visible under Principle X; watchers, timers, and streams MUST be
  limited to event-driven work and the documented slow reconciliation fallback. No periodic
  work may run solely to detect that nothing changed.
- Event handling MUST be incremental (update the affected row/stack) rather than
  re-listing everything on every event.
- Long-running streams MUST be supervised: if `docker events` exits, the service MUST
  reconnect with backoff and surface the degraded state.

Rationale: a persistent desktop widget is measured by what it costs all day, not by what
it does on demand.

### VII. Keyboard-First, Predictable Interaction

The card MUST remain usable with the interaction it exposes, and keyboard use MUST be scoped
to the focused mode of the passive widget.

- The card is a passive desktop widget and MUST NOT own global keyboard navigation. It takes
  keyboard focus only on click, and only for the search field.
- While the search field is focused, Left/Right (or Ctrl+Tab) MUST switch tabs in a stable
  order with a visible focus indicator; Escape MUST return focus to the desktop. There is no
  keybind that focuses the card and no global keyboard navigation mode beyond this focused
  mode.
- Every interactive element MUST have distinct default, hover, pressed, focused, pending,
  and disabled states.
- Actions MUST be single-click and confirm-free, per the product intent; safety comes from
  the allowlist, not from confirmation dialogs.
- While an action is pending, the control MUST show progress and prevent duplicate
  submission; on completion it MUST reflect the resulting state or the error.
- Iconography MUST be consistent across the card (same glyph and position for the same
  meaning) and every icon-only control MUST have an accessible label.

Rationale: a passive always-visible card cannot hold a system-wide keyboard focus chain without
becoming a tabbed desktop surface; the owner-required FR-004 makes the search field the only
focus owner, and the focused mode above preserves fast, unambiguous keyboard use within that
scope.

### VIII. Mockable Docker Access and Documented Verification

Docker access MUST be substitutable with fixtures so the UI can be developed and reviewed
without a Docker daemon.

- A fixture mode MUST exist that feeds representative JSON (populated containers, stacks,
  images, networks, volumes, and events) through the same parsing path as real output.
- Fixtures MUST cover: populated data, empty state, malformed output, a delayed
  long-running action, Docker daemon down, and permission denied.
- The repository MUST document manual verification steps for Quickshell, including
  launching the widget, verifying the focused-mode keyboard behavior (focused tab switching
  via Left/Right or Ctrl+Tab, and Escape returning focus to the desktop), and exercising
  start/stop against a disposable container.
- Any new behavior MUST ship with the fixture or manual verification that demonstrates it.

Rationale: without a fixture seam, safety and resilience rules can only be verified on a
machine that happens to have Docker running, which makes regressions invisible.

### IX. Minimal Dependency Surface

dockbar MUST depend only on Quickshell, the Docker CLI, and standard Omarchy/Arch tools.

- No package managers, runtimes, frameworks, plugins, or vendored libraries may be added
  without a constitution amendment.
- The Docker socket MUST NOT be accessed through an additional client library when the CLI
  and `docker events` suffice.
- Code MUST remain a self-contained Quickshell configuration; it MUST NOT require a
  background service, database, or network endpoint of its own.

Rationale: every dependency is another update path on a rolling-release system and another
thing that can break a widget whose job is to be unobtrusive.

### X. Plain Always-Visible Desktop Card (NON-NEGOTIABLE)

The widget MUST render as a single plain, always-visible desktop card on the Hyprland
`Bottom` layer. It MUST NOT implement popup show/hide behavior, an IPC control surface, a
toggle keybinding, top-bar or Omarchy plugin integration, or focus-loss dismissal.
Visibility MUST be constant for the lifetime of the running Quickshell configuration; the
only way to hide the card is to stop that configuration.

- No `IpcHandler`, `toggle()`/`show()`/`hide()` control API, or keybinding snippet may exist.
- Focus loss MUST NOT hide, collapse, or reset the card.
- The card MUST NOT register with the top bar or an Omarchy shell plugin.
- Placement MUST be deterministic from configuration (screen, corner, offset, size), not
  from transient pointer or focus state.
- The card MAY accept keyboard focus for Principle VII interaction, but gaining or losing
  focus MUST NOT change its visibility.
- The surface MUST remain `Bottom` layer with `exclusiveZone: 0`; it MUST NOT reserve
  desktop space or float above normal windows.

Rationale: an always-visible card is an ambient desktop fixture, not a summoned popup.
Removing popup, IPC, and focus-driven visibility eliminates a whole class of state and
makes the card's presence predictable across reloads, monitor changes, and shell restarts.

## Additional Constraints — Docker Command Allowlist

This list is exhaustive. Adding, removing, or broadening an entry is a constitution
amendment under Governance.

**Permitted read-only commands**

| Command | Purpose |
|---|---|
| `docker ps` (including `-a`, `--format`, `--filter`) | List containers |
| `docker images` (including `--format`) | List images |
| `docker network ls` (including `--format`) | List networks |
| `docker volume ls` (including `--format`) | List volumes |
| `docker inspect` | Inspect container/stack metadata |
| `docker events` (including `--format`, `--filter`) | Live state stream |
| `docker version`, `docker info` | Daemon availability and permission checks |
| `docker compose ls` (including `-a`, `--format`) | List stacks |
| `docker compose ps` | List stack containers |
| `docker compose -p <project> ps` | List one stack's containers |

**Permitted mutating commands**

| Command | Scope |
|---|---|
| `docker start <container>` | Container only |
| `docker stop <container>` | Container only |
| `docker compose -p <project> start` | Stack only |
| `docker compose -p <project> stop` | Stack only |

**Forbidden verbs (non-exhaustive; anything unlisted is forbidden)**

`run`, `create`, `rm`, `rmi`, `prune`, `container prune`, `image prune`, `volume prune`,
`network prune`, `system prune`, `pull`, `push`, `build`, `tag`, `commit`, `import`,
`export`, `save`, `load`, `exec`, `cp`, `update`, `restart`, `kill`, `pause`, `unpause`,
`rename`, `attach`, `plugin`, `swarm`, `node`, `secret`, `config`, `login`, `logout`,
`compose up`, `compose down`, `compose create`, `compose rm`, `compose build`, `compose pull`,
`compose restart`, `compose kill`, `compose run`, `compose exec`, `compose cp`.

Constraints on permitted commands:

- No global flags that redirect the daemon, context, config, or host
  (`-H`, `--context`, `--config`, `DOCKER_HOST`) may be passed by dockbar.
- `-p <project>` is permitted only on the Compose commands enumerated above.
- No shell metacharacters, command substitution, or pipelines in any invocation.
- `docker compose stop` MUST NOT be used with `--volumes`, `--rmi`, or any flag that
  extends its effect beyond stopping.

## Development Workflow & Quality Gates

- **Review gate**: every change MUST be checked against Principles I–X, with explicit
  attention to whether any new Docker invocation matches the allowlist.
- **Allowlist gate**: a change that adds or alters a Docker invocation without amending
  this constitution MUST be rejected.
- **Fixture gate**: UI changes MUST be reviewable in fixture mode without Docker running.
- **Verification gate**: the change author MUST record the manual Quickshell verification
  performed, including the daemon-down and empty-state paths where relevant.
- **Theme gate**: visual changes MUST be checked against at least one non-default Omarchy
  theme and MUST apply live without a restart.
- **Idle gate**: changes that add timers, watchers, or streams MUST state their steady-state
  cost while the always-visible card is running and how it is bounded.
- **Visibility gate**: changes MUST NOT add popup show/hide behavior, an IPC control
  surface, a toggle keybinding, top-bar or Omarchy plugin registration, or focus-loss
  dismissal; the card remains a single always-visible `Bottom`-layer surface.

## Governance

This constitution supersedes ad-hoc practice for dockbar. Where this document and any
other project guidance conflict, this document wins until formally amended.

**Amendment procedure**

1. Propose the amendment in writing: the exact principle or allowlist entry, the reason,
   and the migration or rollback impact.
2. Any change that adds a mutating Docker action REQUIRES an amendment; it cannot be
   shipped as an implementation detail, configuration flag, or "temporary" path.
3. Obtain explicit maintainer approval before implementation.
4. Update this file, the Sync Impact Report, and the version line together in one change.
5. Re-verify affected sections against the quality gates above.

**Versioning policy** — semantic versioning:

- MAJOR: removal or redefinition of a principle, or any change that widens permitted
  mutations in a backward-incompatible way.
- MINOR: new principle or section, or materially expanded guidance.
- PATCH: clarifications, wording, typo fixes, and non-semantic refinements.

**Compliance review** — every review and release MUST confirm:

- no Docker invocation outside the allowlist;
- read-only resources remain display-only;
- no hardcoded color outside the two semantic action colors;
- Docker access still flows through the single service singleton;
- failure, empty, and permission-denied states remain reachable and visible;
- steady-state idle cost remains near zero;
- the card remains a single always-visible `Bottom`-layer surface with no IPC, toggle
  keybinding, top-bar integration, or focus-loss dismissal;
- the card's keyboard scope is limited to the focused search-field mode and its
  documented focused tab-switching behavior.

**Version**: 2.0.0 | **Ratified**: 2026-12-07 | **Last Amended**: 2026-12-07
