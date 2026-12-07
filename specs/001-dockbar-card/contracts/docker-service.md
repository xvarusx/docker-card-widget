# Contract: DockerService

`services/DockerService.qml` is a Quickshell singleton and the sole owner of Docker access. No other
file may create a `Process` for Docker or construct a Docker command.

## Public properties

| Property | Type | Semantics |
|---|---|---|
| `containers` | `ListModel<Container>` | live containers, ordered per data-model |
| `stacks` | `ListModel<Stack>` | derived Compose projects |
| `images` | `ListModel<Image>` | read-only inventory |
| `networks` | `ListModel<Network>` | read-only inventory |
| `volumes` | `ListModel<Volume>` | read-only inventory |
| `availability` | string | `loading` \| `available` \| `daemonDown` \| `permissionDenied` \| `error` |
| `availabilityError` | `AvailabilityError` \| null | message, failing operation, retry flag |
| `streamConnected` | bool | true while `docker events` is running |
| `mode` | string | `live` \| `mock` |
| `lastRefreshAt` | real | epoch ms of last completed refresh |

Models are read-only to callers. Mutating a model directly is a contract violation.

## Signals

```qml
signal availabilityChanged(string state, string message)
signal refreshed(string tab)                             // stacks | images | containers | networks | volumes
signal actionStateChanged(string targetId, string state) // queued | running | succeeded | failed
signal actionFailed(string targetId, string message)
signal streamStateChanged(bool connected)
```

## Methods

```qml
function refreshAll(): void
function refreshTab(string tab): void
function retryLastRead(): void      // re-runs the failed read; used by ErrorBanner
function clearActionError(string targetId): void

function startContainer(string id): void
function stopContainer(string id): void
function startStack(string project): void
function stopStack(string project): void
```

All methods are asynchronous and return `void`. Results are observed through model updates and
signals. No method blocks, waits, or returns command output. There is no `setActive`, `show`,
`hide`, `toggle`, or visibility-related method: the card is always visible.

## Mutating surface (exhaustive)

| Method | Command |
|---|---|
| `startContainer(id)` | `docker start <id>` |
| `stopContainer(id)` | `docker stop <id>` |
| `startStack(project)` | `docker compose -p <project> start` |
| `stopStack(project)` | `docker compose -p <project> stop` |

These four are the entire mutation surface. There is no generic `runAction`, `exec`, `run`,
`command`, or `raw` method. Adding a fifth requires a constitution amendment.

Read-only invocations are fixed as listed in `research.md` R3 and are not callable from the UI.

## Container action enforcement

`startContainer` and `stopContainer` MUST consult the explicit state table from `data-model.md`
before spawning:

| State | Allowed method |
|---|---|
| `created`, `exited` | `startContainer` |
| `running`, `paused`, `restarting` | `stopContainer` |
| `dead`, `removing`, `unknown`, anything else | none |

A method that does not match `availableAction` is rejected before spawning, with
`actionFailed(id, "action not available in state <state>")`. No derived formula may override the
table.

## Error semantics

| Condition | Contract behavior |
|---|---|
| Identifier invalid | Reject before spawning; `actionFailed(targetId, "invalid identifier")`; no process |
| Action not allowed in state | Reject before spawning; row `actionError`; no process |
| Daemon down (`docker info` non-zero) | `availability = daemonDown`, message from stderr; actions hidden |
| Permission denied substring | `availability = permissionDenied` |
| Other read failure | `availability = error`; `availabilityError` set; `ErrorBanner` renders above intact tab content (unaffected tabs stay usable) and offers retry via `retryLastRead()` |
| Action non-zero exit | Row returns to prior state, `actionError` holds `ActionRequest.error` (first stderr line, ≤120 chars) |
| Compose + fallback both fail | Row shows original Compose error annotated as `"fallback also failed"` (≤120 chars); real state preserved |
| Action timeout (15 s) | Process killed; `actionFailed(..., "timed out")` |
| Malformed JSON line | Line dropped, counted; refresh continues; no state wipe |
| Event stream exit | `streamConnected = false` (card footer shows `"live updates paused"`), backoff reconnect, full refresh and indicator clear on reconnection |

A refused start/stop is always a row error, never the generic card-level `error` state.

## Invariants

1. **Allowlist**: every Docker argv is produced by the frozen builder map in R13. No string
   concatenation, no shell, no `sh -c`.
2. **Argv safety**: identifiers are validated and passed as separate argv elements; no value may
   begin with `-`.
3. **Fail closed**: any check failure refuses the command; it never degrades to a broader command.
4. **State table**: `availableAction` is the only authority for container controls; no formula.
5. **Reconciliation**: success is confirmed by re-reading the target; no optimistic state.
6. **Single writer**: only the service writes Docker models.
7. **Non-blocking**: every Docker invocation is a `Process`; the UI thread never waits.
8. **Always active**: the event stream and debounce live for the lifetime of the shell
   configuration; focus changes do not stop them.
9. **Bounded work**: refresh coalesces; at most one full refresh and one targeted refresh per
   debounce window; action queue serialized through one `Process`.
10. **Mock parity**: in `mode === "mock"`, the same methods and signals are used; fixture data flows
    through the same parsers.
11. **Long-session bounds**: models, timers, counters, and error history stay bounded over multi-hour
    runs (error history capped at 50 entries).

## Fixture mode

`Quickshell.env("MOCK_DOCKER") === "1"` selects `mode = "mock"`. `MOCK_SCENARIO` selects the data
set:

| Scenario | Files |
|---|---|
| `populated` (default) | `fixtures/populated/*.json` |
| `empty` | `fixtures/empty/*.json` (empty arrays) |
| `malformed` | `fixtures/malformed/containers.json` (truncated line plus valid rows) |
| `delayed` | `fixtures/delayed/action.json` (slow start/stop response) |
| `daemon-down` | `fixtures/errors/daemon-down.json` |
| `permission-denied` | `fixtures/errors/permission-denied.json` |
| `generic` | `fixtures/errors/generic.json` (generic read failure with retry) |

Fixture mode:

- Loads the selected files through the same parse path as live output.
- Simulates 300 ms command latency; the `delayed` scenario raises action latency to the configured
  delay so pending and timeout behavior are observable.
- Mutates in-memory fixture state on start/stop and emits the corresponding event.
- Emits `fixtures/populated/events.json` as a scripted event stream.
- Shows a persistent `MOCK` badge so fixture data cannot be mistaken for live data.
