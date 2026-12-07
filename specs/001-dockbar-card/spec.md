# Feature Specification: dockbar — Desktop Docker Control Card

**Feature Branch**: `001-dockbar-card` (no git branch created)

**Created**: 2026-12-07

**Status**: Draft

**Revised**: 2026-12-07 — presentation corrected to an always-visible Bottom-layer card; popup,
IPC, keybinding, and focus-loss dismissal removed; container state table, generic error state,
timing measurements, and transparency/blur sourcing clarified.

**Input**: User description: "Build dockbar: a plain always-visible desktop card on the Hyprland
Bottom layer for viewing and controlling Docker resources. Five tabs — Stacks, Images,
Containers, Networks, Volumes. Stacks show name, running/total services, aggregate status, with
start-all/stop-all. Containers show name, image, status, uptime or exit info, ports, with start
(green play) when stopped and stop (red square) when running. Images, networks, and volumes are
read-only. The only actions are start and stop. Appearance follows the active Omarchy theme and
system transparency/blur, updating live. Content updates automatically when Docker state changes.
Each tab has search/filter and a count badge. States: loading, empty, Docker not running,
permission denied. Out of scope: logs, exec/shell, graphs, remote hosts, editing compose files."

## Clarifications

### Session 2026-12-07

- Q: When a stack is started or stopped, should dockbar use the Compose project command or act on each container by its Compose project label? → A: Compose project command first, with a fallback to the project's labeled containers when the compose file is no longer on disk.
- Q: For a stack with some services running and some stopped, what should the row offer? → A: Both actions — start-all starts only non-running services, stop-all stops only running ones.
- Q: How should dockbar reach Docker, and should it require a particular permission model? → A: Docker CLI with JSON-formatted output, following the user's active local context; rootless and docker-group setups are both supported.
- Q: How is the card presented, placed, and dismissed? → A: It is never opened or dismissed. It is a plain always-visible card anchored to a fixed configured position on the Bottom layer, with editable anchor/margin/size constants, no exclusive zone, and click-through outside its bounds.
- Q: Which sources are authoritative for theme colors and for opacity/blur, and how are live changes detected? → A: Colors from the active Omarchy theme definition; opacity/blur from live Hyprland decoration settings; changes detected by watching theme files/symlink and Hyprland's config-reloaded event, not by polling.
- Q: Which container states expose start or stop? → A: Start for created and exited; stop for running, paused, and restarting; no action for dead or removing.
- Q: What should the card show when a read fails for a reason other than daemon-down or permission-denied? → A: A generic error state with an ErrorBanner and a retry control.
- Q: How are the SC-001, SC-002, SC-004, and SC-013 timing targets measured? → A: SC-001 is activation-to-final-state within 3 s; SC-002 is event-to-row within 2 s; SC-004 is change-notification-to-repaint within 1 s; SC-013 has no timing target because its former 150 ms dismissal target was removed with the popup.
- Q: How are transparency and blur sourced? → A: Transparency and opacity are one Hyprland opacity value applied as surface alpha; blur requires the configured `layerrule = blur, dockbar`.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Start or Stop a Container Without a Terminal (Priority: P1)

A developer notices that a service they use occasionally is not running. They look at the card,
switch to the Containers tab, find the container by name, and press the green play control. The
card shows a spinner on that row, then the row flips to running with an updated uptime. Later they
stop it with the red square control and see it become exited with the time it stopped.

**Why this priority**: This is the reason the feature exists. Everything else supports the act of
changing a container's state from the desktop, and this slice alone delivers the core value.

**Independent Test**: With Docker running and at least one stopped and one running container, use
the card's Containers tab to start the stopped container and verify it runs; stop the running
container and verify it stops. No other tab has to be functional for this to be valuable.

**Acceptance Scenarios**:

1. **Given** a stopped container, **When** the user activates its start control, **Then** a pending
   indicator replaces the control, the container becomes running, the row shows running status and
   current uptime, and the control becomes a stop control.
2. **Given** a running container, **When** the user activates its stop control, **Then** a pending
   indicator replaces the control, the container becomes exited, the row shows exited status and
   exit time, and the control becomes a start control.
3. **Given** a container that is already running, **When** the user inspects its row, **Then** only
   the stop control is offered; no start control is shown or reachable.
4. **Given** a start or stop that fails, **When** the command returns an error, **Then** the row
   shows a short, plain-language error, the pending indicator clears, and the row's true state is
   restored rather than optimistically changed.
5. **Given** a container action is pending, **When** the user activates the same control again,
   **Then** no second action is sent and the control remains visibly pending.
6. **Given** a paused container, **When** the user inspects its row, **Then** the row shows paused
   status, offers only the stop control, and offers no start control (start would not resume it).
7. **Given** a container action is still pending, **When** the action settles, **Then** the row
   shows the reconciled real state rather than a stale pending indicator, even if Docker state or
   the desktop theme changed in the meantime.

---

### User Story 2 - Start or Stop a Whole Stack (Priority: P2)

A user has a Compose project whose services are partially running. They switch to the Stacks tab, see
the project with a partial status such as "3 of 5 services running," and press stop-all to shut the
project down cleanly, or start-all to bring all of it up.

**Why this priority**: Multi-container projects are the common unit of work, and controlling them
as a group removes repetitive per-container clicks. It builds on container control but is
independently demonstrable.

**Independent Test**: With one Compose project having a mix of running and stopped services, use
start-all and then stop-all on its row and verify every service in the project changes state and
the aggregate status follows.

**Acceptance Scenarios**:

1. **Given** a stack with at least one stopped service, **When** the user activates start-all,
   **Then** the row shows a pending indicator, all of the stack's services become running, and the
   row shows "N of N services running" with a running aggregate status.
2. **Given** a stack with at least one running service, **When** the user activates stop-all,
   **Then** all services in the stack stop and the row shows "0 of N services running" with a
   stopped aggregate status.
3. **Given** a stack where some services are running and some are exited, **When** the row is
   displayed, **Then** the partial count is shown (e.g., "2 of 4 services running") and both valid
   actions are offered, with the aggregate status marked partial rather than claiming fully running.
4. **Given** a stack with zero running services, **When** the row is displayed, **Then** only
   start-all is offered.
5. **Given** a stack with all services running, **When** the row is displayed, **Then** only
   stop-all is offered.
6. **Given** start-all is pending, **When** a new Docker event reports an intermediate service
   starting, **Then** the row keeps its pending indicator until the action settles and the row is
   reconciled to the final state.
7. **Given** start-all fails for one service, **When** the action completes, **Then** the row shows
   an error naming the stack, the count reflects the services that did start, and no further action
   is attempted automatically.
8. **Given** a stack whose compose file has been moved or deleted, **When** the user activates
   start-all or stop-all, **Then** the action still applies to that project's existing containers
   and the row reports the resulting state rather than refusing with a missing-file error.

---

### User Story 3 - Trust What the Card Shows and How It Looks (Priority: P2)

A user looks at the card and expects it to already reflect reality: containers they started in a
terminal appear as running without pressing refresh, and a container that dies on its own becomes
exited on screen. When they switch their desktop theme, the card recolors immediately, keeps the
same transparency and blur behavior as the rest of the desktop, and never becomes unreadable.

**Why this priority**: Stale or foreign-looking UI destroys trust in the controls. The card is
ambient, so correctness of state and fidelity to the desktop are part of the product, not polish.

**Independent Test**: Change Docker state from outside the card and confirm the card updates with
no user action. Switch the desktop theme while the card is visible and confirm colors, transparency,
and blur follow, with readable text, and no restart.

**Acceptance Scenarios**:

1. **Given** the card is visible, **When** a container is started or stopped from outside the card,
   **Then** the affected row updates within a short, bounded interval without a manual refresh.
2. **Given** the card is visible, **When** the active theme changes, **Then** every themed color,
   the surface opacity (which is the transparency), and blur treatment update in place while the
   card stays visible.
3. **Given** a theme whose palette makes default text low-contrast, **When** the card renders,
   **Then** text contrast is adjusted to remain readable (at least 4.5:1 against surface) and the
   start/stop semantics still read as green and red with distinct play/stop shapes.
4. **Given** the Docker daemon stops while the card is visible, **When** the card next observes state,
   **Then** it shows a clear "Docker is not running" state with guidance, keeps the card usable
   (tabs and search still respond), and recovers automatically when the daemon returns.
5. **Given** the user lacks permission to access Docker, **When** the card loads, **Then** it shows
   a distinct permission-denied state that explains the cause and does not present start/stop
   controls as if they could succeed.

---

### User Story 4 - Browse Images, Networks, and Volumes Safely (Priority: P3)

A user wants to check disk footprint or see which networks and volumes exist. They switch to the
corresponding tab, read the details, and see whether a resource is in use. There is no way to
modify these resources from the card.

**Why this priority**: Read-only inventory answers real questions but is not required for the
start/stop loop, so it follows the control stories.

**Independent Test**: With images, networks, and volumes present, switch to each tab and verify the
listed details and in-use indicators are correct, and that no mutating control exists anywhere on
those tabs.

**Acceptance Scenarios**:

1. **Given** images exist, **When** the Images tab is shown, **Then** each row shows repository and
   tag, a shortened image identifier, size, created date, and whether it is in use by a container.
2. **Given** networks exist, **When** the Networks tab is shown, **Then** each row shows name,
   driver, scope, and the number of attached containers.
3. **Given** volumes exist, **When** the Volumes tab is shown, **Then** each row shows name, driver,
   and whether it is in use by a container.
4. **Given** any read-only tab, **When** the user hovers, focuses, or activates any row,
   **Then** no start, stop, delete, prune, or other mutating affordance appears.
5. **Given** an image, network, or volume is referenced by a container, **When** its row is shown,
   **Then** it is marked in use; when nothing references it, it is marked unused.

---

### User Story 5 - Find a Resource Quickly (Priority: P4)

A user with many containers types part of a name or image into the tab's filter and sees the list
narrow immediately, with the count badge reflecting what remains.

**Why this priority**: Search matters at scale but is not needed to prove the core loop.

**Independent Test**: Populate a tab with many items, type a partial, case-insensitive match, and
verify only matching rows remain and the badge reflects the filtered result.

**Acceptance Scenarios**:

1. **Given** a tab with items, **When** the user types a query, **Then** rows filter as the user
   types, matching case-insensitively against the fields displayed in that tab.
2. **Given** a filter is active, **When** the list is displayed, **Then** the count badge reflects
   the number of visible matching items, and clearing the filter restores the full count.
3. **Given** a filter matches nothing, **When** the list is displayed, **Then** a "no matches"
   message appears that is distinct from the tab's genuine empty state.
4. **Given** the user switches tabs, **When** the new tab appears, **Then** its own filter state is
   shown independently of the previous tab's filter.

---

### Edge Cases

- **Stack with mixed container states**: the row MUST report running/total honestly and mark the
  aggregate as partial, not running and not stopped.
- **Stack whose compose file is gone**: the stack still appears from its containers; start-all and
  stop-all MUST act on the project's existing containers instead of failing on the missing file. If
  both the Compose command and the per-container fallback fail, the row shows the original Compose
  error annotated as `"fallback also failed"` and preserves the real state.
- **Stack with one-shot services exiting 0**: one-shot services that exit 0 count as not running.
  `startStack` succeeds when the command succeeds and state is re-read; the stack may legitimately
  remain `partial` with `startAllowed` kept true.
- **Container exits immediately after start**: the card MUST NOT leave the row stuck on pending; it
  MUST reconcile to exited with the new exit information and MUST NOT auto-retry the start.
- **Theme switch while the card is visible**: colors and the single Hyprland opacity value used as
  surface alpha MUST update in place; blur follows its layer rule; no restart, no blank frame, no
  unreadable text.
- **Blur layer rule absent**: the card renders with its configured opacity but no blur, shows no
  error, and the `layerrule = blur, dockbar` prerequisite is documented.
- **Docker daemon unavailable at startup and at runtime**: distinct state, recoverable without
  restarting the card.
- **Permission denied**: distinct state; start/stop controls are not presented as usable.
- **Generic read failure**: the card shows `ErrorBanner` with a retry control; unrelated tabs stay
  usable, retry re-runs the failed read, and the banner clears when the read succeeds.
- **Container in a non-actionable state**: `dead` and `removing` rows show no action control; if the
  daemon refuses a listed action, the row shows a short error and keeps the real state.
- **Empty tab**: per-tab empty message; a tab with zero items must not look like a loading tab.
- **Very slow or hung action**: pending feedback remains visible; the user can still switch tabs,
  search other tabs, and read state; a timeout produces an error rather than an indefinite spinner.
- **Duplicate rapid activation**: a second activation while pending is ignored.
- **Resource disappears mid-interaction**: an item removed outside the card (e.g., its container is
  gone) is dropped from the list without an error dialog.
- **Long names and many ports**: rows stay legible; text across all five tabs truncates with
  `ElideRight` rather than breaking layout, and ports show at most 3 entries followed by `"+N"`.
- **Container with no published ports**: ports area shows an explicit "none" rather than blank.
- **Card always visible**: the card never pauses, hides, or stops updating on focus change; refresh
  and visual activity stay event-driven so an idle desktop is not charged for the card.
- **Monitors with different scale factors**: the card renders at its fixed anchor on the configured
  monitor with that monitor's scaling and never renders partially on another monitor.
- **No matching filter results**: distinct from empty tab, as described in User Story 5.
- **Action attempted while Docker becomes unavailable**: error is reported on the row and the card
  transitions to the daemon-down state.

## Requirements *(mandatory)*

### Functional Requirements

**Tabs and navigation**

- **FR-001**: The card MUST present exactly five tabs: Stacks, Images, Containers, Networks,
  Volumes.
- **FR-002**: Each tab MUST show a count badge reflecting the items currently visible in that tab.
- **FR-003**: Each tab MUST provide its own search/filter field, retaining its query independently
  for the life of the running desktop session.
- **FR-004**: Keyboard focus MUST be acquired only by clicking the card, and only for the search
  field. While focused: `Left`/`Right` or `Ctrl+Tab` MUST switch tabs in the canonical FR-001 order
  (wrapping modulo 5 tabs) with a visible focus indicator, the search field MUST accept typing to
  filter the active tab, and `Escape` MUST release keyboard focus back to the desktop. Tab switching
  and start/stop activation MUST remain operable with a pointer, and the card MUST NOT capture
  keyboard input while unfocused.
- **FR-005**: Each container row MUST show name, image, status (created, running, paused,
  restarting, exited, dead, removing, or other daemon-reported state), uptime when running or exit
  information when stopped, and published ports (at most 3 shown, then `+N`, or an explicit
  `"none"`). All text across all five tabs MUST truncate with right-elision (`ElideRight`) rather
  than breaking layout, and tab lists MUST scroll inside a clipped container with no hard row cap.
**Containers**

- **FR-006**: Container controls MUST follow this state table exactly:

  | Container state | Offered control |
  |---|---|
  | `created` | Start (green play) |
  | `exited` | Start (green play) |
  | `running` | Stop (red square) |
  | `paused` | Stop (red square) |
  | `restarting` | Stop (red square) |
  | `dead` | None |
  | `removing` | None |

  Any other daemon-reported state MUST offer no control until it resolves to a state in this table.
  This table is authoritative; no separate derived start/stop formula may override it.
- **FR-007**: The card MUST NOT expose a start or stop control for a state outside the FR-006 table.
  If the daemon refuses an action for a listed state, the row MUST show a short error and MUST keep
  the real state rather than optimistically changing it.

**Stacks**

- **FR-008**: Each stack row MUST show the project name, running/total service count, and an
  aggregate status that distinguishes all-running, all-stopped, and partial.
- **FR-009**: A stack MUST offer start-all when at least one service is not running, and stop-all
  when at least one service is running; when partial, both MUST be offered. Start-all MUST affect only
  services that are not running, and stop-all MUST affect only services that are running.
- **FR-010**: Stack actions MUST apply to the Compose project as a whole; per-service controls are
  not shown inside a stack row. When the project's compose file is no longer available, a stack
  action MUST still operate on that project's existing containers rather than becoming unavailable. If
  both the Compose command and the per-container fallback fail, the stack row MUST show the original
  Compose error annotated as `"fallback also failed"` and preserve the real state.

**Read-only resources**

- **FR-011**: The Images tab MUST show repository:tag, a shortened identifier, size, created date,
  and an in-use/unused indicator, and MUST render no action column or action controls.
- **FR-012**: The Networks tab MUST show name, driver, scope, and attached-container count, and MUST
  render no action column or action controls.
- **FR-013**: The Volumes tab MUST show name, driver, and an in-use/unused indicator, and MUST render
  no action column or action controls.
- **FR-014**: An image, network, or volume MUST be marked in use when at least one container
  references it; otherwise it MUST be marked unused.

**Action feedback and safety**

- **FR-015**: While an action is in flight, the originating row MUST show a pending indicator (a
  rotating arc spinner replacing the action icon, with no artificial minimum display time) and MUST
  ignore repeated activation of the same action.
- **FR-016**: A failed action MUST produce a short, plain-language error on the affected row that
  identifies the operation and clears once a later attempt or state update supersedes it.
- **FR-017**: The card MUST NOT offer, invoke, or hint at any operation other than start or stop on
  containers and stacks; create, delete, remove, prune, update, pull, build, restart, exec, and
  edit operations MUST NOT exist anywhere in the experience. All Docker CLI invocations MUST adhere to
  the constitution's command allowlist (`Constitution §Additional Constraints`) and
  `contracts/docker-service.md`; permitted read-only operations are `list`, `inspect`, `events`, and
  `info`.
- **FR-018**: Start and stop MUST NOT require confirmation; the single activation is the commitment.

**Appearance**

- **FR-019**: All colors MUST derive from the active Omarchy theme definition. Transparency and
  opacity are one setting, not two: a single live Hyprland opacity value applied as the card
  surface's alpha. That value MUST NOT be approximated or hardcoded. Blur MUST follow the live
  Hyprland decoration setting and requires the user's Hyprland configuration to contain
  `layerrule = blur, dockbar`; without that rule the card MUST render without blur and the
  prerequisite MUST be documented. The only fixed semantic colors are green (`#2ea043`) for start and
  red (`#f85149`) for stop; each MUST maintain at least `3:1` contrast against the surface (blended
  toward black or white when needed).
- **FR-020**: Theme and appearance changes MUST apply while the card is visible, without restarting
  the card or the desktop shell, and MUST be detected from change notifications rather than
  continuous polling.
- **FR-021**: The card MUST remain readable under any theme, including themes with low-contrast
  palettes (text contrast against surface MUST meet at least 4.5:1 by blending toward black or white
  when needed), MUST NOT rely on color alone for status (`StatusDot` pairs shape and color) or to
  distinguish start from stop (play triangle and stop square shapes plus labels also differ).

**Live state**

- **FR-022**: The card MUST update automatically when Docker state changes, without a manual
  refresh control, driven by Docker's own state-change notifications plus a debounced, targeted
  refresh rather than frequent polling. When the live event stream is disconnected
  (`streamConnected` is false), the card footer MUST show a subtle `"live updates paused"`
  indicator and clear it automatically upon reconnection.
- **FR-023**: An action's outcome MUST be reconciled against actual Docker state rather than
  assumed from the request.
- **FR-024**: The card MUST remain visible for the life of the running shell configuration and MUST
  NOT suspend, pause, or stop updating on focus change. Event-driven updates stay active, and only
  the documented slow reconciliation fallback may add background work.

**States**

- **FR-025**: The card MUST show a loading state while initial data is being gathered.
- **FR-026**: Each tab MUST show its own empty state when it has zero items (`"No stacks"`,
  `"No images"`, `"No containers"`, `"No networks"`, `"No volumes"`), distinct from a
  filtered-to-nothing state. While a tab has zero items, its search field MUST remain visible and
  disabled.
- **FR-027**: The card MUST show a Docker-not-running state with plain-language guidance, and MUST
  recover automatically when the daemon becomes available.
- **FR-028**: The card MUST show a permission-denied state distinct from daemon-down, explaining
  that the user cannot access Docker, and MUST NOT present actions that will fail.
- **FR-029**: Search, tab switching, and reading other tabs MUST remain responsive while any action
  or slow operation is in progress.

**Scope**

- **FR-030**: The card MUST NOT provide logs, shell/exec access, resource graphs, remote host
  management, or Compose file editing.

**Presentation and placement**

- **FR-031**: The card MUST be a plain always-visible desktop surface, never a popup, overlay, or
  toggleable window. It MUST anchor to a fixed configured position (a configured monitor corner)
  using editable placement constants (persisted in `settings.json`) for anchor, margins, and size;
  it MUST render on the desktop's Bottom layer and MUST NOT reserve desktop space (no exclusive
  zone).
- **FR-032**: Pointer input outside the card's bounds MUST pass through to windows beneath; the card
  MUST NOT create a full-screen input-capturing surface or block clicks outside its own area.
- **FR-033**: Exactly one card instance MUST exist, created and owned by the shell configuration. The
  card MUST NOT expose a show/hide/toggle control, an IPC control surface, a keybinding hook, a
  top-bar entry, or a shell-plugin registration.
- **FR-034**: The card MUST honor the configured monitor's scale factor and the system's font scaling
  so that rows and text remain legible and do not overlap on any connected monitor.
- **FR-035**: Docker access MUST use the user's configured local Docker environment, supporting
  rootless and group-authorized daemons equally; permission denial MUST surface as the state in
  FR-028 rather than as the generic error state in FR-036.

**Generic errors**

- **FR-036**: The card MUST show a generic error state for failures that are neither daemon-down nor
  permission-denied. The state MUST display an error banner (`ErrorBanner`) with a plain-language
  message and a retry control. Retry MUST re-run the failed read and update the card in place. The
  generic error state MUST be distinct from loading, empty, daemon-down, and permission-denied.

### Key Entities

- **Container**: A runnable unit identified by name and image; carries a daemon-reported status
  (created, running, paused, restarting, exited, dead, removing, or other), a start time or exit
  time, and published ports. Supports start or stop only as the FR-006 state table allows.
- **Stack**: A Compose project grouping one or more services/containers; carries a name, service
  counts, and an aggregate status derived from its members. Supports start-all and stop-all.
- **Image**: An immutable image identified by repository and tag, with a shortened identifier,
  size, created date, and a derived in-use flag. Read-only.
- **Network**: A Docker network with name, driver, scope, and a derived attached-container count.
  Read-only.
- **Volume**: A Docker volume with name, driver, and a derived in-use flag. Read-only.
- **Action request**: A user-initiated start or stop scoped to exactly one container or one stack,
  with a lifecycle of idle → pending → succeeded or failed.
- **Filter query**: A per-tab, case-insensitive text query applied to that tab's displayed fields,
  which drives the visible rows and the count badge.
- **Availability state**: The card-level condition describing whether Docker is reachable
  (loading, available, daemon-not-running, permission-denied, generic error) alongside per-tab
  empty and no-match states. A generic error renders `ErrorBanner` with a retry control above
  intact tab content; it covers failures that are not daemon-down or permission-denied.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For a typical local container, 95% of start and stop operations reach a confirmed
  final state (running or exited) or a visible error within 3 seconds, measured from control
  activation to the row showing the final state or error, over at least 20 operations.
- **SC-002**: A Docker state change made outside the card is reflected on screen within 2 seconds
  for 95% of observed changes while the card is visible, measured from the event timestamp to the
  row update, over at least 20 changes.
- **SC-003**: The card shows usable content within 1 second of first render for an environment with
  up to 50 containers, 200 images, 100 networks, and 100 volumes.
- **SC-004**: A theme or appearance change is fully applied while the card is visible within 1
  second, measured from the change notification to the fully repainted card, with zero restarts and
  zero unreadable-text reports during review, over at least 10 changes.
- **SC-005**: 100% of mutating affordances found in an audit are start or stop on a container or
  stack; zero destructive affordances exist.
- **SC-006**: At steady state with the card visible, measured idle CPU is below 1% of a single core
  over a 5-minute sample, and no recurring disk or process activity attributable to the card is
  observed.
- **SC-007**: With the card visible and an action pending, tab switching and typing in a filter
  respond within 100 ms, and no interaction is frozen for more than 200 ms.
- **SC-008**: Filtering a 200-row tab returns visible results within 200 ms per keystroke.
- **SC-009**: Daemon-down, permission-denied, generic error, empty, and loading states are each
  reachable and visually distinct in review; zero crashes or unhandled-state blank screens occur
  across those scenarios in a 20-run verification pass.
- **SC-010**: In a moderated first-use test with 5 users, at least 4 can stop a running container
  and start a stopped one within 15 seconds each, without instructions.
- **SC-011**: The card recovers from a daemon stop/start cycle without restarting the card, observed
  in 100% of 10 attempts.
- **SC-012**: A container that exits immediately after start leaves no row stuck in a pending state
  in 100% of 20 attempts.
- **SC-013**: The card renders at its configured anchor, margins, and size in 100% of shell starts,
  reserves no desktop space (windows maximize to the full work area), and pointer input outside its
  bounds reaches the window beneath in 100% of attempts.
- **SC-014**: At 100%, 150%, and 200% display scaling, every row, label, and control remains fully
  visible with no clipped text or overlap in review.
- **SC-015**: In-use indicators and attached-container counts match the containers Docker reports in
  100% of a 50-image, 50-network, and 50-volume sample, including resources referenced only by
  stopped containers.
- **SC-016**: A forced generic read failure shows `ErrorBanner` with a usable retry control in 100%
  of 10 attempts, and retry clears the banner and repopulates the affected section once the failure
  is removed.
- **SC-017**: Clicking the card grants keyboard focus to the search field, `Left`/`Right` or
  `Ctrl+Tab` switches tabs (wrapping modulo 5) with a visible focus indicator, typing filters the
  active tab, and `Escape` releases focus to the desktop without changing card visibility in 100% of
  10 attempts.
- **SC-018**: Steady-state RSS memory stays under 150 MB at target scale (`≤50` containers, `≤200`
  images, `≤100` networks, `≤100` volumes).
- **SC-019**: Over an 8-hour continuous session, models, timers, counters, and error history exhibit
  no unbounded growth (error history capped at 50 entries).

## Assumptions

- Only the local Docker environment reachable by the current user's desktop session is in scope;
  remote hosts and multi-daemon management are excluded. Rootless and docker-group setups are both
  supported.
- Docker is the only supported container runtime; Podman and other engines are out of scope.
  Allowed Docker CLI invocations are governed by the constitution's command allowlist
  (`Constitution §Additional Constraints`) and `contracts/docker-service.md`; read-only operations
  are `list`, `inspect`, `events`, and `info`.
- The user either has permission to access Docker or will see the permission-denied state; the card
  does not manage group membership or credentials.
- A "stack" corresponds to a Compose project as Docker reports it; projects without accessible
  Compose metadata are not invented or reconstructed. Stack actions prefer the Compose project and
  fall back to the project's labeled containers when the compose file is unavailable.
- "In use" means referenced by at least one container known to Docker, whether that container is
  running or stopped. The flag is derived during the same state read that populates the tab; no
  separate filesystem scan or pruning analysis is performed.
- Transparency and opacity are the same setting: one live Hyprland opacity value applied as the card
  surface's alpha. The card has no separate transparency control.
- Blur requires the user's Hyprland configuration to contain `layerrule = blur, dockbar`. The card
  cannot enable the rule by itself; without it the card renders without blur.
- The generic error state covers failures that are neither daemon-down nor permission-denied; it is
  not used for a refused start or stop, which is reported on the affected row (FR-007).
- Automatic updates use Docker's state-change notifications with a short debounce and a targeted
  refresh of the affected row; a slow periodic reconciliation exists only as a fallback.
- Relative times (e.g., "up 2 hours", "exited 5 minutes ago") are acceptable for uptime and exit
  information; exact timestamps are not required.
- Filtering is case-insensitive substring matching across the fields displayed in that tab; no
  query language, boolean operators, or saved filters are required.
- Count badges show the number of currently visible rows, so an active filter reduces the badge and
  clearing it restores the total.
- The active tab and each tab's filter are retained for the life of the running shell configuration;
  there is no close/reopen cycle that resets them.
- Default ordering is predictable and stable: stacks alphabetically by project name; containers
  running first, then paused, then stopped, alphabetical within each group; images by
  repository:tag; networks and volumes alphabetically by name.
- A pending action continues to completion across theme changes, Docker events, and shell
  configuration reloads; the row shows the reconciled real state rather than a stale pending
  indicator.
- Start and stop take effect immediately with no confirmation dialog, as stated in the product
  rules.
- The card is a plain always-visible `Bottom`-layer surface anchored to editable constants for
  anchor, margins, and size on a configured monitor. It reserves no desktop space, is click-through
  outside its bounds, has no show/hide control, IPC surface, keybinding hook, top-bar entry, or
  shell-plugin registration, and only its search fields take keyboard focus.
- The project root is `/home/oussema/.config/quickshell/docker-card`, symlinked as
  `/home/oussema/.config/quickshell/dockbar` per the implementation plan and quickstart guide.
