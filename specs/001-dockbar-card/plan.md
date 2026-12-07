# Implementation Plan: dockbar — Desktop Docker Control Card

**Branch**: `001-dockbar-card` | **Date**: 2026-12-07 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/001-dockbar-card/spec.md`

## Summary

dockbar is a single Quickshell configuration that renders one plain, always-visible desktop card on
the Hyprland `Bottom` layer. The card has five tabs (Stacks, Images, Containers, Networks, Volumes)
and controls a local Docker daemon. The only mutations are start and stop on containers and stacks.

All Docker access goes through one `DockerService` singleton with exactly four mutating methods:
`startContainer`, `stopContainer`, `startStack`, and `stopStack`. There is no generic `runAction`
entry point. A `Theme` singleton reads the live Omarchy theme and Hyprland decoration values. A
`Settings` singleton owns the fixed anchor, margins, and size. UI components are small readers of
those singletons and never construct Docker commands.

Presentation is a fixed `Bottom`-layer surface anchored to a configured corner, with no exclusive
zone and click-through outside its bounds. There is no popup, IPC handler, toggle keybinding,
top-bar or shell-plugin integration, or focus-loss dismissal. Only the search field takes keyboard
focus.

The plan is grounded in the installed environment: Quickshell 0.3.2, Docker 29.10.1, Compose 5.8.1,
Hyprland 0.57.2, Qt 6.12.1, and Omarchy's state-based theme directory.

## Technical Context

**Language/Version**: QML (Qt 6.12 / Quickshell 0.3.2, Omarchy-distributed build)

**Primary Dependencies**: Quickshell (`Quickshell.Io` — `Process`, `SplitParser`, `StdioCollector`,
`FileView`; `Quickshell.Wayland` — `PanelWindow`, `WlrLayershell`; `Quickshell.Hyprland` — `rawEvent`
only), Docker CLI 29.x with Compose 5.x plugin, `hyprctl`. No package or library is added. No
`IpcHandler` and no focused-monitor dependency.

**Storage**: No database. One optional `settings.json` for placement and fixture JSON files under
`fixtures/`. Docker state is never persisted by the card.

**Testing**: Fixture mode (`MOCK_DOCKER=1` plus `MOCK_SCENARIO`) drives the same parsing/state path
as live output. Manual verification is documented in `quickstart.md`; `tests/allowlist-guard.sh`
checks the command surface. No unit-test framework is added (Quickshell has no bundled runner and
Principle IX forbids new dependencies).

**Target Platform**: Omarchy on Arch Linux, Wayland/Hyprland, local session.

**Project Type**: Desktop shell card — one Quickshell configuration within the user's Quickshell
configuration root.

**Performance Goals**: Steady-state idle below 1% of one core over five minutes, steady-state RSS
under 150 MB at target scale, and no unbounded growth in models, timers, counters, or error history
(capped at 50 entries) over an 8-hour session, with no periodic work beyond the supervised event
stream and the documented unhealthy-stream reconciliation fallback; state changes reflected ≤2 s;
filtering a 200-row tab ≤200 ms per keystroke; no UI stall >200 ms; start/stop settles ≤3 s for
typical local containers; theme changes apply ≤1 s.

**Constraints**: Zero destructive Docker commands; one four-method mutation surface; all IO
non-blocking; no polling as primary refresh; no hardcoded palette except two semantic action colors;
only Docker CLI + hyprctl + Quickshell; one card instance; fixed anchor/margins/size; `Bottom` layer;
`exclusiveZone: 0`; click-through outside the card; only search takes keyboard focus; generic error
state with `ErrorBanner` and retry; one Hyprland opacity value applied as surface alpha; blur
requires the documented `layerrule = blur, dockbar` prerequisite.

**Scale/Scope**: ≤50 containers, ≤200 images, ≤100 networks, ≤100 volumes (lists scroll inside a
clipped `ListView` with no hard row cap); one local daemon.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Gate | Plan evidence | Status |
|---|---|---|---|
| I. Safety first | Only start/stop; one allowlist; argv only; fail closed | `DockerService` exposes exactly four mutating methods; frozen builder map; identifiers validated and passed as argv; no shell; invalid or non-actionable requests fail before spawning | PASS |
| II. Read-only elsewhere | Images/networks/volumes display-only | No action columns or controls; service exposes no mutating methods for them | PASS |
| III. Live theme fidelity | Live Omarchy colors; Hyprland opacity/blur; SystemPalette fallback; live updates | `Theme` reads `~/.local/state/omarchy/current/theme`, falls back to `SystemPalette`, enforces a 4.5:1 text-vs-surface contrast floor and 3:1 contrast for `startColor` (`#2ea043`)/`stopColor` (`#f85149`), uses Qt's system font point size as base, reads `hyprctl -j getoption`, applies one `surfaceAlpha`, and documents the layer rule for blur | PASS |
| IV. Single service, small components | One Docker singleton; UI never shells out; non-blocking IO | `DockerService` is the sole Docker `Process` owner; tabs receive models and callbacks; all IO asynchronous | PASS |
| V. Resilience | Daemon down, permission denied, empty, slow, malformed output handled visibly | Availability states include `daemonDown`, `permissionDenied`, and generic `error` with `ErrorBanner` retry; row errors, timeouts, and fixtures cover the rest | PASS |
| VI. Event-driven, near-zero idle | Events + targeted refresh; no aggressive polling | `docker events` with 300 ms debounce; targeted inspect/refresh; slow reconciliation only while the stream is unhealthy | PASS |
| VII. Keyboard-first | Fully usable without a pointer; tabs switchable by keyboard in the focused mode | Design implements the focused keyboard mode from amended Constitution VII (v2.0.0): click-granted search focus; Left/Right (or Ctrl+Tab) switch tabs; Escape returns focus; FR-004 keeps pointer operability and unfocused no-capture | PASS |
| VIII. Mockable and documented | Fixture mode + manual verification | Fixtures cover populated, empty, malformed, delayed, daemon-down, permission-denied, and generic error; manual verification covers focused-mode keyboard behavior and keyboard search (Constitution VIII v2.0.0) | PASS |
| IX. Minimal dependencies | Quickshell + Docker CLI + stock tools only | No new runtime, library, or service; `hyprctl` is a stock Omarchy tool | PASS |
| X. Plain always-visible card | Bottom layer; no popup, IPC, keybinding, top-bar, focus dismissal | `DockerCard.qml` is a fixed Bottom-layer `PanelWindow`; `shell.qml` has no `IpcHandler`; placement comes from `Settings`; focus does not change visibility | PASS |

**Gate result: PASS.** Design is complete. Constitution VII and VIII were amended (v2.0.0) to
define the focused keyboard mode for the passive always-visible card, which resolved the former
keyboard deviation; the design artifacts now align with the amended constitution and the clarified
spec. There are no unresolved clarifications.

## Project Structure

### Documentation (this feature)

```text
specs/001-dockbar-card/
├── plan.md                 # This file
├── research.md             # Phase 0 decisions
├── data-model.md           # Phase 1 entities and transitions
├── quickstart.md           # Phase 1 run/verify guide
├── contracts/
│   ├── docker-service.md   # Read/write surface and invariants
│   └── theme-service.md    # Live theme and Hyprland appearance
├── checklists/
│   ├── requirements.md
│   └── implementation-readiness.md
└── tasks.md                # Phase 2 (/speckit.tasks, not created here)
```

`contracts/ipc.md` is intentionally absent: there is no IPC control surface.

### Source Code (repository root)

```text
shell.qml                     # Scope: Settings, Theme, DockerService, DockerCard
DockerCard.qml                # Fixed Bottom-layer PanelWindow; anchors/margins/size from Settings
Settings.qml                  # settings.json via FileView + JsonAdapter (screen, anchor, margins, size)
TabBar.qml                    # Tab strip (Stacks, Images, Containers, Networks, Volumes) with pointer + focused Left/Right / Ctrl+Tab switching and count badges

services/
├── qmldir                    # Singleton registrations
├── DockerService.qml         # Strict four-method Docker surface, parsers, models, events
└── Theme.qml                 # Live Omarchy colors, surface alpha, radius, blur state

tabs/
├── StacksTab.qml
├── ImagesTab.qml
├── ContainersTab.qml
├── NetworksTab.qml
└── VolumesTab.qml

components/
├── ResourceRow.qml           # Shared row shell: hover, error slot, read-only mode
├── ActionButton.qml          # Play/stop icons + rotating arc spinner pending state, fixed semantic colors
├── StatusDot.qml             # State shape + color (filled, ring, half, etc.) plus text label (not color-only)
├── SearchField.qml           # The only keyboard-focusable control
├── EmptyState.qml            # Per-tab empty and no-match states
└── ErrorBanner.qml           # Generic error message plus retry

fixtures/
├── populated/
│   ├── containers.json
│   ├── stacks.json
│   ├── images.json
│   ├── networks.json
│   ├── volumes.json
│   └── events.json
├── empty/
│   └── *.json                # Empty arrays for every collection
├── malformed/
│   └── containers.json       # Truncated line plus valid rows
├── delayed/
│   └── action.json           # Slow start/stop response for pending/error tests
└── errors/
    ├── daemon-down.json
    ├── permission-denied.json
    └── generic.json

tests/
└── allowlist-guard.sh        # Fails on Docker verbs outside the allowlist

settings.example.json
```

**Structure Decision**: One flat Quickshell configuration, mirroring the sibling cards
(`~/.config/quickshell/hw-card`, `ai-card`): a `Scope` entry, one fixed `PanelWindow`, three
singletons, and small UI components. `Settings.qml` is added because placement is user-editable and
must not depend on focus or pointer state. `ErrorBanner.qml` is a first-class component because the
generic error state is part of the availability model.

## Complexity Tracking

No constitution deviations remain open.

| Resolved deviation | Resolution | Notes |
|---|---|---|
| FR-004 keyboard scope conflicted with unamended Principles VII/VIII (keyboard-switchable tabs, keyboard verification). | Constitution amended to v2.0.0: keyboard is scoped to the focused mode of the passive card (click-granted search focus; Left/Right or Ctrl+Tab switch tabs; Escape returns focus; no global navigation). FR-004 kept as written. | Resolved by the Constitution v2.0.0 amendment; design now passes Principles VII and VIII without deviation. |

## Post-Design Constitution Re-check

After Phase 1 artifacts (data model, contracts, quickstart):

- **I**: `contracts/docker-service.md` exposes exactly four mutating methods and one allowlist; no
  other contract can mutate.
- **II**: read-only tab models contain no action fields.
- **III**: `contracts/theme-service.md` uses the state theme path, `SystemPalette` fallback,
  `hyprctl getoption`, one `surfaceAlpha`, and the documented blur layer rule.
- **IV**: `DockerService` owns every command and process; tabs are readers.
- **V**: data-model availability states and quickstart scenarios cover daemon-down,
  permission-denied, generic error, empty, malformed, and delayed input.
- **VI**: research R5 and the service contract limit refresh to events plus a documented unhealthy-
  stream fallback.
- **VII/VIII**: resolved via the Constitution v2.0.0 amendment defining the focused keyboard mode;
  design artifacts now pass the amended principles.
- **IX**: artifact review shows no added package.
- **X**: the plan and quickstart contain no popup, IPC, keybinding, bar, or focus-dismissal path.

Result: **PASS** — design artifacts re-checked against the amended constitution; no open governance
deviations.
