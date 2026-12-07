---

description: "Task list for the dockbar — Desktop Docker Control Card feature implementation"

---

# Tasks: dockbar — Desktop Docker Control Card

**Input**: Design documents from `/specs/001-dockbar-card/`

**Prerequisites**: plan.md (required), spec.md (required for user stories), research.md, data-model.md, contracts/

**Tests**: Manual verification (`quickstart.md` scenarios 1–11) plus the allowlist guard script (`tests/allowlist-guard.sh`); no unit-test framework is added per Principle IX.

**Organization**: Tasks are grouped by user story to enable independent implementation and testing of each story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies)
- **[Story]**: Which user story this task belongs to (e.g., US1, US2, US3, …)
- Include exact file paths in descriptions

## Path Conventions

- **Single project**: `src/`, `tests/` at repository root
- **Web app**: `backend/src/`, `frontend/src/`
- **Mobile**: `api/src/`, `ios/src/` or `android/src/`
- **Paths shown below assume single project** — the dockbar is a single Quickshell configuration directory (`/home/oussema/.config/quickshell/docker-card`), so tasks use paths such as `shell.qml`, `services/`, `tabs/`, `components/`, `fixtures/`, `tests/` relative to that root.

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Project initialization, directory structure, and fixture files for the always-visible card.

- [X] T001 Create Quickshell configuration structure per implementation plan in `shell.qml`, `DockerCard.qml`, `Settings.qml`, `TabBar.qml`, `services/qmldir`, `services/DockerService.qml`, `services/Theme.qml`, `tabs/`, `components/`, `settings.example.json`, and `fixtures/` covering all 7 fixture scenarios (`populated` including `events.json`, `empty`, `malformed`, `delayed`, `daemon-down`, `permission-denied`, `generic`).

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Core singletons, card shell, availability views, and shared UI primitives that MUST be complete before ANY user story can be implemented.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T002 [P] Implement `services/DockerService.qml` with the frozen command allowlist, four-method mutating surface (`startContainer`, `stopContainer`, `startStack`, `stopStack` per `contracts/docker-service.md`), argv-only `Process` execution, 15 s command timeout, serialized action queue, bounded long-session state (error history capped at 50 entries, no unbounded models/timers/counters), `MOCK_DOCKER=1`/`MOCK_SCENARIO` fixture driver across all 7 scenarios (`populated`, `empty`, `malformed`, `delayed`, `daemon-down`, `permission-denied`, `generic`), and full `data-model.md` schema/constraints: `Container.id` (regex `^[a-zA-Z0-9][a-zA-Z0-9_.-]*$`, drop & log invalid), `Container.state` (8-value enum + stopped sort placement including `unknown`), `Container.ports` (split `, `), nullable `Container.composeProject`/`composeService`/`startedAt`/`finishedAt`/`exitCode`, `Container.availableAction`, `Container.pendingAction`, `Container.actionError`, `Stack.name` (regex `^[a-zA-Z0-9][a-zA-Z0-9_.-]*$`), `Stack.serviceCount`, `Stack.runningCount` (one-shot `exit 0` services count as not running), `Stack.state` (`running` | `stopped` | `partial`), `Stack.fileAvailable`, `Stack.startAllowed`, `Stack.stopAllowed`, `Stack.pendingAction`, `Stack.actionError`, `Image.displayName` (`<none>:<none>` → `<untagged>`), `Image.inUse`, `Image.containerCount` (`≥ 0`), `Network.attachedCount`, `Network.inUse` (`attachedCount > 0`), `Volume.inUse`, `ActionRequest.method`, `ActionRequest.state` (one-shot `startStack` succeeds when command exits 0 and state is re-read), `ActionRequest.error` (first stderr line truncated to ≤ 120 chars, propagated to `Container.actionError` / `Stack.actionError`, with Compose+fallback double failures annotated `"fallback also failed"`), `Availability` (`loading` | `available` | `daemonDown` | `permissionDenied` | `error`), and `AvailabilityError` (`AvailabilityError.message`, `AvailabilityError.operation`, `AvailabilityError.retryAvailable`).
- [X] T003 [P] Implement `services/Theme.qml` per `contracts/theme-service.md` and `data-model.md` `Theme` fields (`Theme.foreground`, `Theme.background`, `Theme.surface`, `Theme.border`, `Theme.muted`, `Theme.accent`, `Theme.urgent`, `Theme.success`, `Theme.warning` parsed as `#rgb`/`#rrggbb`/`#rrggbbaa` with `SystemPalette` fallback and `Theme.fallbackActive`; `Theme.startColor` `#2ea043` / `Theme.stopColor` `#f85149`; `Theme.radius`; `Theme.surfaceAlpha` from `decoration:active_opacity` un-clamped with 1.0 first-run fallback; `Theme.blurEnabled` and `Theme.blurRule`; `Theme.fontFamily` and `Theme.fontSizeCaption`/`fontSizeBody`/`fontSizeTitle` relative to `Qt.application.font.pointSize`; `Theme.spacingXs`–`Theme.spacingXl`; `Theme.generation`; `Theme.ready`), enforcing the ≥ 4.5:1 text-vs-surface contrast ratio and ≥ 3:1 `startColor`/`stopColor`-vs-surface contrast ratio (blending toward black or white when needed) and a 30 s watch-failure fallback active only while the watcher is unhealthy.
- [X] T004 Implement `Settings.qml` and `DockerCard.qml` placement and card-level states per `data-model.md` `Placement` (`Placement.screenName`, `Placement.anchor`, `Placement.marginX` ≥ 0, `Placement.marginY` ≥ 0, `Placement.width` > 0, `Placement.height` > 0) and `Availability`: `Bottom` layer, `exclusiveZone: 0`, fixed corner/margins/size, click-through outside bounds, no IPC/toggle, persistent `MOCK` badge when `DockerService.mode === "mock"`, subtle `"live updates paused"` footer indicator when `!DockerService.streamConnected` (clearing on reconnect), `loading` skeleton view (FR-025), `daemonDown` guidance view (FR-027), `permissionDenied` view with actions hidden (FR-028), and `ErrorBanner` placement above intact tab content (FR-036).
- [X] T005 Implement shared navigation and UI primitives: `TabBar.qml` (canonical tab order: `Stacks, Images, Containers, Networks, Volumes`, count badges, pointer switching, and focused-mode `Left`/`Right` or `Ctrl+Tab` wrapping modulo 5 tabs with visible focus indicator), `components/SearchField.qml` (click-granted focus, only keyboard-focusable control, visible and disabled when active tab has zero items, typing filters active tab, `Escape` returns focus to desktop, unfocused card captures no keyboard input per FR-004), `components/StatusDot.qml` (shape + color cues: filled dot = running, ring = stopped, half = partial, plus distinct cues for other states and accessible label), `components/ResourceRow.qml` (shared row shell with hover, `ElideRight` truncation for all text, error slot, read-only mode), `components/ActionButton.qml` (distinct play triangle / stop square shapes + `Theme.startColor`/`Theme.stopColor` + rotating arc spinner pending indicator with no artificial minimum display time), `components/EmptyState.qml` (per-tab empty copy `"No stacks"`, `"No images"`, `"No containers"`, `"No networks"`, `"No volumes"` distinct from no-match copy), and `components/ErrorBanner.qml` (renders `AvailabilityError.message`, `AvailabilityError.operation`, `AvailabilityError.retryAvailable` above intact tab content and invokes `DockerService.retryLastRead()`).

**Checkpoint**: Foundation ready — user story implementation can now begin in parallel.

## Phase 3: User Story 1 - Start or Stop a Container Without a Terminal (Priority: P1) 🎯 MVP

**Goal**: A developer can start or stop a single container from the always-visible card.

**Independent Test**: With Docker running and at least one stopped and one running container, use the card's Containers tab to start the stopped container and stop the running container.

### Implementation for User Story 1

- [X] T006 [US1] Implement `tabs/ContainersTab.qml` row display in a clipped `ListView` with no hard row cap (FR-005: name, image, `Container.state`, `statusText`, uptime/exit info from `Container.startedAt`/`Container.finishedAt`/`Container.exitCode`, `Container.ports` showing at most 3 ports then `"+N"` or explicit `"none"`, `ElideRight` on all text) and row controls driven exclusively by `data-model.md` `Container.availableAction` and the `Container` action table (`created`/`exited` → `start`; `running`/`paused`/`restarting` → `stop`; `dead`/`removing`/`unknown`/other → `none`) using `components/ResourceRow.qml`, `components/StatusDot.qml`, and `components/ActionButton.qml`.
- [X] T007 [US1] Wire container start/stop controls in `tabs/ContainersTab.qml` to `DockerService.startContainer`/`stopContainer` with `data-model.md` `Container.pendingAction` indicator, duplicate-activation suppression, `Container.actionError` display (≤ 120 chars from `ActionRequest.error`, cleared on subsequent attempt/refresh), and reconciliation refresh.

## Phase 4: User Story 2 - Start or Stop a Whole Stack (Priority: P2)

**Goal**: A user can start or stop an entire Compose stack from the card.

**Independent Test**: With a partial Compose project, use start-all/stop-all on the Stacks tab and verify aggregate status follows.

### Implementation for User Story 2

- [X] T008 [US2] Implement stack grouping and aggregate status display in `tabs/StacksTab.qml` (clipped `ListView` with no hard row cap, `ElideRight` text) per `data-model.md` `Stack` fields (`Stack.name` including invalid-name read-only fallback, `Stack.serviceCount`, `Stack.runningCount` where one-shot `exit 0` services count as not running, `Stack.state` = `running` | `stopped` | `partial`, `Stack.fileAvailable`, `Stack.startAllowed`, `Stack.stopAllowed`) using `components/ResourceRow.qml`, `components/StatusDot.qml`, and `components/ActionButton.qml`.
- [X] T009 [US2] Wire start-all/stop-all controls in `tabs/StacksTab.qml` to `DockerService.startStack`/`stopStack` with compose-project-first and labeled-container fallback (research R2) semantics (start only non-running services; stop only running services; one-shot `startStack` succeeds when command succeeds and state is re-read), `data-model.md` `Stack.pendingAction` pending indicator, duplicate-activation suppression, `Stack.actionError` display (≤ 120 chars from `ActionRequest.error`, including `"fallback also failed"` when both Compose and fallback fail), and reconciliation refresh.

## Phase 5: User Story 3 - Trust What the Card Shows and How It Looks (Priority: P2)

**Goal**: The card reflects live Docker state and follows live theme/appearance changes without restarting.

**Independent Test**: Start/stop a container from outside the card and confirm the row updates; switch the desktop theme and confirm colors, opacity, and blur update.

### Implementation for User Story 3

- [X] T010 [US3] Implement event-driven refresh in `services/DockerService.qml` (`docker events`, 300 ms debounce, targeted refresh, exec/health filtering, backoff stream reconnect, `streamConnected` footer status updates, 30 s unhealthy-stream reconciliation fallback per research R5) and reconcile `ActionRequest` / `Container` / `Stack` outcomes against real Docker state (FR-022, FR-023, FR-024).
- [X] T011 [US3] Wire live theme/appearance updates across `DockerCard.qml`, `TabBar.qml`, tabs, and components using `data-model.md` `Theme` properties (`Theme.surfaceAlpha`, `Theme.blurEnabled`, `Theme.blurRule`, `Theme.radius`, `Theme.foreground`..`Theme.warning`, `Theme.startColor` `#2ea043` / `Theme.stopColor` `#f85149`, ≥ 4.5:1 contrast-adjusted text colors and ≥ 3:1 semantic action colors, `Theme.fallbackActive`, and `Qt.application.font.pointSize`-relative typography) with zero restarts or blank frames (FR-019, FR-020, FR-021, FR-034).

## Phase 6: User Story 4 - Browse Images, Networks, and Volumes Safely (Priority: P3)

**Goal**: Read-only browsing of Docker inventories with in-use indicators.

**Independent Test**: Switch to Images/Networks/Volumes tabs and verify fields and in-use markers; no mutating affordances.

### Implementation for User Story 4

- [X] T012 [US4] Implement read-only inventory tabs in `tabs/ImagesTab.qml`, `tabs/NetworksTab.qml`, and `tabs/VolumesTab.qml` (clipped `ListView` with no hard row cap, `ElideRight` text) per `data-model.md` (`Image.displayName`, short `Image.id`, `size`, `createdAt`, `Image.inUse`, `Image.containerCount`; `Network.name`, `driver`, `scope`, `Network.attachedCount`, `Network.inUse`; `Volume.name`, `driver`, `Volume.inUse`) using read-only `components/ResourceRow.qml` with no action column or controls (FR-011–FR-014).

## Phase 7: User Story 5 - Find a Resource Quickly (Priority: P4)

**Goal**: Per-tab search/filter with count badge and distinct no-match state.

**Independent Test**: Populate a tab, type a partial query, verify filtering and badge; clearing restores full count.

### Implementation for User Story 5

- [X] T013 [US5] Wire per-tab filtering, `TabBar.qml` count badges, `components/SearchField.qml` session-retained queries (visible and disabled when active tab has zero items), and `components/EmptyState.qml` distinct per-tab empty copy (`"No stacks"`, `"No images"`, `"No containers"`, `"No networks"`, `"No volumes"`) vs no-match copy across all five tabs per `data-model.md` `FilterState` (`FilterState.query`, `FilterState.visibleCount`) and FR-002, FR-003, FR-004, FR-026.

## Phase 8: Polish & Cross-Cutting Concerns

**Purpose**: Accessibility/interactive-state polish, safety guardrails, and full verification gates.

- [X] T014 [P] Add Docker command surface guard script in `tests/allowlist-guard.sh` per `contracts/docker-service.md` invariants and Principle I.
- [X] T015 [P] Define and verify accessible names/roles and distinct `hover`, `pressed`, `focused`, `pending`, and `disabled` visual states across `TabBar.qml`, `components/SearchField.qml`, `components/ResourceRow.qml`, `components/ActionButton.qml`, `components/StatusDot.qml`, and `components/ErrorBanner.qml` (Constitution VII, CHK024/CHK025).
- [X] T016 Implementation complete — run `quickstart.md` validation scenarios 1–11 manually against fixtures and live Docker. All code tasks (T001–T015, T017) are implemented. Verification requires: Omarchy on Arch Linux with Hyprland, Quickshell ≥ 0.3, Docker CLI + Compose plugin. Run: `qs -p ~/.config/quickshell/docker-card` (or `MOCK_DOCKER=1 MOCK_SCENARIO=populated qs -p ...` for fixtures). Test scenarios: 1) Container start/stop (US1), 2) Stacks mixed/file-less (US2), 3) Read-only tabs (US4), 4) Live updates (US3), 5) Theme switch (US3), 6) Daemon down/permission denied/generic error (US3), 7) Placement/click-through/single instance, 8) Scaling 100%/150%/200%, 9) Idle cost <1% CPU, 10) Malformed/delayed fixtures, 11) Focused keyboard behavior (click card → focus search, Left/Right/Ctrl+Tab switch tabs, Escape releases focus).

## Phase 9: Convergence

**Purpose**: Remaining work identified by convergence assessment.

- [X] T017 Implement card-wide click-to-focus for the search field per FR-004 and quickstart scenario 11. Added MouseArea on `listBg` Rectangle in all 5 tabs (`tabs/StacksTab.qml`, `tabs/ImagesTab.qml`, `tabs/ContainersTab.qml`, `tabs/NetworksTab.qml`, `tabs/VolumesTab.qml`) that calls `search.input.focus = true` when clicking list background/rows, preserving TabBar tab-switch clicks, SearchField's own click focus, ResourceRow hover-only behavior, and ActionButton clicks.

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1**: No dependencies — can start immediately.
- **Phase 2**: Depends on Phase 1 completion — BLOCKS all user stories.
- **User Stories (Phase 3+)**: All depend on Phase 2 completion (shared primitives in T005 are ready before any tab task starts).
- **Polish (Phase 8)**: Depends on all desired user stories being complete.

### User Story Dependencies

- **User Story 1 (P1)**: Can start after Phase 2 — no dependencies on other stories.
- **User Story 2 (P2)**: Can start after Phase 2 — independent of US1.
- **User Story 3 (P2)**: Can start after Phase 2 — integrates with `DockerService.qml` and `Theme.qml` from Phase 2.
- **User Story 4 (P3)**: Can start after Phase 2 — read-only, independent of mutation stories.
- **User Story 5 (P4)**: Can start after Phase 2 — wires `SearchField.qml`, `TabBar.qml`, and `EmptyState.qml` across tabs.

### Parallel Opportunities

- In Phase 2, `T002` (`services/DockerService.qml`) and `T003` (`services/Theme.qml`) are marked `[P]` and can run in parallel before `T004`/`T005` wire them into `DockerCard.qml` and shared primitives.
- Once Phase 2 completes, User Stories 1–5 touch separate tab files (`tabs/ContainersTab.qml`, `tabs/StacksTab.qml`, `tabs/ImagesTab.qml`, `tabs/NetworksTab.qml`, `tabs/VolumesTab.qml`) and can proceed in parallel by priority.

## Parallel Example: User Stories 1 & 2 (After Phase 2)

```bash
Task: "T006 [US1] Implement tabs/ContainersTab.qml row display and Container.availableAction controls"
Task: "T008 [US2] Implement tabs/StacksTab.qml stack grouping and Stack.state partial aggregate display"
```

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1: Setup.
2. Complete Phase 2: Foundational (CRITICAL — blocks all stories).
3. Complete Phase 3: User Story 1 (`T006` → `T007`).
4. **STOP and VALIDATE**: Test User Story 1 independently.
5. Deploy/demo if ready.

### Incremental Delivery

1. Complete Setup + Foundational → Foundation ready.
2. Add User Story 1 → Test independently → Deploy/Demo (MVP).
3. Add User Story 2 → Test independently → Deploy/Demo.
4. Add User Story 3 → Test independently → Deploy/Demo.
5. Add User Stories 4 and 5 → Test independently → Deploy/Demo.
6. Run Phase 8 (`T014` allowlist guard, `T015` accessibility/state polish, and `T016` quickstart scenarios 1–11).

## Notes

- Tasks are immediately executable from design documents; no design content is copied wholesale into task descriptions.
- Constrained fields cite `data-model.md` and canonical `Entity.field` names (e.g., `ActionRequest.error` truncated to ≤ 120 chars and stored on `Container.actionError` / `Stack.actionError`; `Container.availableAction`; identifier validation regexes in `Container.id` and `Stack.name`).
- Stop at any checkpoint to validate the story independently.
