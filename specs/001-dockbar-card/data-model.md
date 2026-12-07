# Data Model: dockbar

All Docker-derived models live in `DockerService` and are read-only to the UI. Appearance lives in
`Theme`; placement lives in `Settings`. Field names below are the public contract; internal parser
fields are not listed.

## Container

| Field | Type | Source | Notes |
|---|---|---|---|
| `id` | string | `docker ps`.`ID` | short ID is the stable key |
| `name` | string | `docker ps`.`Names` | first name if several |
| `image` | string | `docker ps`.`Image` | reference as shown by Docker |
| `state` | enum | `docker ps`.`State` | `created`, `running`, `paused`, `restarting`, `exited`, `dead`, `removing`, `unknown` |
| `statusText` | string | `docker ps`.`Status` | includes health suffix when present |
| `runningFor` | string | `docker ps`.`RunningFor` | relative uptime / age |
| `ports` | string[] | `docker ps`.`Ports` | split on `, `; empty → UI shows `"none"`; UI shows at most 3 then `"+N"` |
| `labels` | map<string,string> | `docker inspect`.`Config.Labels` | not parsed from `ps` |
| `composeProject` | string \| null | labels | `com.docker.compose.project` |
| `composeService` | string \| null | labels | `com.docker.compose.service` |
| `imageId` | string | `docker inspect`.`Image` | `sha256:…`; used for in-use cross-check |
| `volumeNames` | string[] | `docker inspect`.`Mounts[].Name` (type volume) | feeds `Volume.inUse` |
| `networkNames` | string[] | `docker inspect`.`NetworkSettings.Networks` keys | feeds `Network.attachedCount` |
| `startedAt` | number \| null | `.State.StartedAt` | epoch ms, null when never started |
| `finishedAt` | number \| null | `.State.FinishedAt` | epoch ms |
| `exitCode` | int \| null | `.State.ExitCode` | shown when exited |
| `availableAction` | enum | lookup in the explicit table below | `start` \| `stop` \| `none` |
| `pendingAction` | enum \| null | service | `start` \| `stop` while queued or running |
| `actionError` | string \| null | service | truncated value from `ActionRequest.error` (≤ 120 chars); cleared on next success or refresh |

### Container action table

| `state` | `availableAction` | UI |
|---|---|---|
| `created` | `start` | green play |
| `exited` | `start` | green play |
| `running` | `stop` | red square |
| `paused` | `stop` | red square |
| `restarting` | `stop` | red square |
| `dead` | `none` | no control |
| `removing` | `none` | no control |
| any other / `unknown` | `none` | no control |

The table is authoritative. There is no derived boolean formula that can override it. A state not
listed in the table gets no action until it resolves to a listed state.

**Validation**: `id` must match `^[a-zA-Z0-9][a-zA-Z0-9_.-]*$`. Rows with an invalid or missing ID
are dropped and the dropped count is logged; they are never action targets.

## Stack

| Field | Type | Source | Notes |
|---|---|---|---|
| `name` | string | `com.docker.compose.project` label; augmented by `compose ls`.`Name` | stable key |
| `serviceCount` | int | group size | distinct services (label `composeService`), containers when absent |
| `runningCount` | int | group count where `state == running` | |
| `state` | enum | derived | `running` (all), `stopped` (none), `partial` (some) |
| `configFiles` | string[] | `compose ls`.`ConfigFiles` | may be empty or stale |
| `fileAvailable` | bool | service | false when the file is missing on disk or Compose says so |
| `containers` | Container[] | derived | project membership |
| `startAllowed` | bool | derived | `runningCount < serviceCount` |
| `stopAllowed` | bool | derived | `runningCount > 0` |
| `pendingAction` | enum \| null | service | `start` \| `stop` |
| `actionError` | string \| null | service | truncated value from `ActionRequest.error` (≤ 120 chars); cleared on next success or refresh |

Both `startAllowed` and `stopAllowed` can be true for a partial stack, as required by FR-009.
One-shot services that exit `0` count as not running (`runningCount` counts only `state == running`);
`startStack` succeeds when the command succeeds and state is re-read, so the stack may legitimately
stay `partial` with `startAllowed == true`.

**Validation**: project name `^[a-zA-Z0-9][a-zA-Z0-9_.-]*$`. Names failing validation are shown
read-only with a reason and get no action controls.

## Image (read-only)

| Field | Type | Source |
|---|---|---|
| `id` | string | `docker images`.`ID` |
| `repository` | string | `docker images`.`Repository` |
| `tag` | string | `docker images`.`Tag` |
| `displayName` | string | `repository:tag` (`<none>:<none>` → `<untagged>`) |
| `size` | string | `docker images`.`Size` |
| `createdAt` | string | `docker images`.`CreatedAt` |
| `inUse` | bool | `Containers > 0`; fallback: container `imageId` match |
| `containerCount` | int | `Containers`, clamped to ≥0 |

No action fields by design.

## Network (read-only)

| Field | Type | Source |
|---|---|---|
| `id` | string | `docker network ls`.`ID` |
| `name` | string | `.Name` |
| `driver` | string | `.Driver` |
| `scope` | string | `.Scope` |
| `attachedCount` | int | count of containers whose `networkNames` contains `name` |
| `inUse` | bool | `attachedCount > 0` |

No action fields by design.

## Volume (read-only)

| Field | Type | Source |
|---|---|---|
| `name` | string | `docker volume ls`.`Name` |
| `driver` | string | `.Driver` |
| `mountpoint` | string | `.Mountpoint` |
| `inUse` | bool | any container `volumeNames` contains `name` |

No action fields by design.

## ActionRequest

| Field | Type | Notes |
|---|---|---|
| `requestId` | int | monotonic |
| `method` | enum | `startContainer` \| `stopContainer` \| `startStack` \| `stopStack` |
| `targetId` | string | container ID or project name |
| `state` | enum | `queued` \| `running` \| `succeeded` \| `failed` |
| `error` | string \| null | first stderr line, truncated to 120 chars |

The four `method` values are the complete mutation surface. There is no `runAction`, `exec`, `raw`,
or arbitrary verb field.

**Lifecycle**:

```text
queued ──> running ──> succeeded
   │          │
   │          └──────> failed (timeout, non-zero exit, allowlist rejection)
   └──────────────────> failed (target vanished, duplicate coalesced elsewhere)
```

A request is removed from the row's `pendingAction` on `succeeded` or `failed`. Success is confirmed
by re-reading the target, not by exit code alone (a container may exit immediately after start). For
`startStack`, if the command succeeds and state is re-read, the request succeeds even when one-shot
services exit `0` (leaving the stack `partial` with `startAllowed == true`). Error history is capped
at 50 entries so long sessions stay bounded.

## Availability

| Value | Meaning | UI |
|---|---|---|
| `loading` | initial probe in flight | skeleton rows |
| `available` | `docker info` exit 0 | tabs render |
| `daemonDown` | daemon unreachable | full-card state + guidance |
| `permissionDenied` | socket permission error | full-card state + guidance, actions hidden |
| `error` | other read failure | `ErrorBanner` above intact tab content with retry |

Transitions: `loading → available | daemonDown | permissionDenied | error`; `available →
daemonDown | permissionDenied | error` on stream exit or failed probe; `daemonDown | permissionDenied
| error → available` on reconnect or successful retry. Recovery never recreates the card.

## AvailabilityError

| Field | Type | Notes |
|---|---|---|
| `message` | string | plain-language first line of the failure |
| `operation` | string | read that failed (e.g., containers, images) |
| `retryAvailable` | bool | true for the generic `error` state |

`ErrorBanner` renders these fields above intact tab content (so unaffected tabs remain usable) and calls `DockerService.retryLastRead()` when retry is activated.
A refused start/stop is a row `actionError`, not an `AvailabilityError`.

## Theme

| Field | Source | Notes |
|---|---|---|
| `foreground`, `background`, `surface`, `border`, `muted`, `accent`, `urgent`, `success`, `warning` | active `colors.toml` | no repo-authored palette |
| `startColor`, `stopColor` | `#2ea043`, `#f85149` | fixed semantic tokens (blended toward black/white if < 3:1 vs `surface`) |
| `radius` | `decoration:rounding` | |
| `surfaceAlpha` | `decoration:active_opacity` | the single opacity/transparency value applied as surface alpha |
| `blurEnabled` | `decoration:blur:enabled` | host blur feature flag |
| `blurRule` | documented prerequisite | always `layerrule = blur, dockbar`; the card does not mutate Hyprland config |
| `fontFamily`, `fontSize*`, `spacing*` | Qt system font base + spacing scale | `fontSizeCaption`/`Body`/`Title` scale relative to `Qt.application.font.pointSize` |
| `generation` | `current/theme.generation` | change signal |
| `ready` | service | true after first successful read |
| `fallbackActive` | service | true when `SystemPalette` supplies colors |

**Validation**: theme keys must parse as `#rgb`/`#rrggbb`/`#rrggbbaa`; malformed keys are ignored
individually. If the whole file is unreadable, `SystemPalette` supplies neutral values and
`fallbackActive` is true. `Theme` computes the contrast ratio of text colors against `surface` (and
`background`); if below `4.5:1`, it blends text toward black or white until it passes (`≥ 4.5:1`).
`startColor` (`#2ea043`) and `stopColor` (`#f85149`) maintain at least `3:1` contrast against
`surface`, blending toward black or white when needed, while play-triangle and stop-square shapes
remain distinct from color.
`surfaceAlpha` is used as read; it is not clamped, approximated, or
substituted based on blur availability. If `hyprctl` is unavailable on first run, the failure
fallback is `surfaceAlpha = 1.0` and `blurEnabled = false` until a live read succeeds. No
repo-authored color literals exist beyond `startColor`/`stopColor`.

## Placement

| Field | Type | Notes |
|---|---|---|
| `screenName` | string | configured monitor; empty means primary at startup |
| `anchor` | enum | `topLeft` \| `topRight` \| `bottomLeft` \| `bottomRight` |
| `marginX` | int | logical pixels; ≥0 |
| `marginY` | int | logical pixels; ≥0 |
| `width` | int | logical pixels; >0 |
| `height` | int | logical pixels; >0 |

Placement is read once at startup from `settings.json` and is not derived from focus, pointer
position, or the focused monitor. The card is re-anchored only when the configured screen is
re-resolved after a monitor change. Validation failures fall back to the documented defaults and log
once.

## FilterState (per tab, UI-owned)

| Field | Type | Notes |
|---|---|---|
| `query` | string | case-insensitive substring |
| `visibleCount` | int | drives the badge |

Fields searched — Stacks: name; Containers: name, image, status text, ports; Images: repository,
tag, short ID; Networks: name, driver; Volumes: name, driver. Query state is retained for the life
of the running shell configuration; there is no close/reopen reset. When a tab has zero items, the
search field remains visible and disabled, and empty copy is `"No stacks"`, `"No images"`,
`"No containers"`, `"No networks"`, and `"No volumes"`. All list text uses `ElideRight`, and tabs
scroll inside a clipped `ListView` with no hard row cap.

## Ordering and identity

- Stacks: `name` ascending.
- Containers: active group (`running`, `restarting`), then `paused`, then stopped group (`created`,
  `exited`, `dead`, `removing`, `unknown`); `name` ascending within groups.
- Images: `displayName` ascending.
- Networks and Volumes: `name` ascending.
- Every model row carries `key`; diffing uses it, so selection and hover survive events.

## Ownership

`DockerService` owns all Docker-derived state and is the only writer. `Theme` owns appearance.
`Settings` owns placement. Tabs and components are pure readers plus callbacks; they never construct
commands or write models.
