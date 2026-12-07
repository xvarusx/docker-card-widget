# Quickstart: dockbar

Run and verify the always-visible card against real Docker and against fixtures. Detailed behavior
lives in [docker-service.md](./contracts/docker-service.md),
[theme-service.md](./contracts/theme-service.md), and [data-model.md](./data-model.md).

## Prerequisites

- Omarchy on Arch Linux with Hyprland running (`hyprctl version`).
- Quickshell ≥ 0.3 (`qs --version`).
- Docker CLI + Compose plugin; the current user can run `docker ps` (rootless or docker group).
- No additional packages.

Check:

```bash
qs --version
docker version --format '{{.Server.Version}}'
docker compose version
hyprctl -j getoption decoration:rounding
hyprctl -j getoption decoration:active_opacity
```

## Run the card (development)

From this repository root:

```bash
qs -p ~/.config/quickshell/docker-card
```

`-p` runs the directory's `shell.qml` directly and reloads QML on save. Because the card is always
visible, it appears immediately at its configured anchor. There is no command, IPC call, keybinding,
or toggle to open it.

## Configure placement

On first run the card writes `settings.json` next to `shell.qml` with the defaults. Edit it while the
shell is stopped, or edit and let the QML reload:

```json
{
  "screenName": "",
  "anchor": "bottomRight",
  "marginX": 24,
  "marginY": 24,
  "width": 420,
  "height": 560
}
```

- `screenName`: exact monitor name from `hyprctl monitors -j`; empty means the primary screen.
- `anchor`: `topLeft`, `topRight`, `bottomLeft`, or `bottomRight`.
- `marginX` / `marginY`: distance from the anchored corner, in logical pixels.
- `width` / `height`: card size in logical pixels.

Placement is fixed. It does not follow focus or the pointer. An invalid value falls back to the
default and logs once.

## Install for daily use

```bash
ln -sfn ~/.config/quickshell/docker-card ~/.config/quickshell/dockbar
```

Run it at login with `qs -c dockbar -d` (or the equivalent autostart entry). Do not add a Hyprland
keybinding: the card has no toggle.

To match the desktop's blur, add the layer rule once (Hyprland applies the blur; the card does not
mutate compositor config):

```conf
layerrule = blur, dockbar
```

Without that rule the card still renders at the live opacity, just without blur. This prerequisite is
documented in the spec and [theme-service.md](./contracts/theme-service.md).

## Fixture mode (no Docker required)

```bash
MOCK_DOCKER=1 MOCK_SCENARIO=populated qs -p ~/.config/quickshell/docker-card
```

Expected: a persistent `MOCK` badge, populated tabs from `fixtures/populated/`, ~300 ms simulated
latency, and start/stop transitions that show pending → success.

Available scenarios:

| `MOCK_SCENARIO` | Purpose |
|---|---|
| `populated` (default) | Full tabs, scripted events, start/stop mutations |
| `empty` | Every collection empty |
| `malformed` | Truncated JSON line plus valid rows |
| `delayed` | Slow start/stop response for pending and timeout checks |
| `daemon-down` | Docker-not-running state |
| `permission-denied` | Permission-denied state |
| `generic` | Generic read failure with `ErrorBanner` and retry |

Example:

```bash
MOCK_DOCKER=1 MOCK_SCENARIO=generic qs -p ~/.config/quickshell/docker-card
```

## Verification scenarios

### 1. Container start/stop (US1, SC-001)

1. Ensure one container is stopped and one is running (`docker ps -a`).
2. Find the stopped container on the Containers tab.
3. Activate the green play. Start a stopwatch at activation.
4. Observe: pending indicator, then running state with current uptime within 3 s; the control becomes
   a red square.
5. Activate the red square on a running container; observe exited state and exit time within 3 s.
6. Confirm only one control is present per row and it matches the FR-006 state table.
7. Repeat to at least 20 start/stop operations; at least 19 must settle or show an error within 3 s.

### 2. Stacks, including mixed and file-less (US2)

1. Pick a Compose project with mixed services (`docker compose ls -a`).
2. Verify the row reports "N of M services running" and a partial status.
3. Run start-all; verify stopped services start and running ones are untouched.
4. Run stop-all; verify only running services stop.
5. Move a test project's compose file away, reload the card, and verify start-all/stop-all still act
   on its containers (fallback path) and report the resulting state.

### 3. Read-only tabs (US4, SC-005)

1. Open Images, Networks, Volumes.
2. Verify the listed fields and in-use/attached indicators.
3. Hover, focus, and activate rows: no action column, button, or mutating affordance may appear.

### 4. Live updates (US3, SC-002)

1. With the card visible on Containers, note the time, then run `docker stop <name>` in a terminal.
2. The row must update within 2 s without interaction.
3. Start it again from outside; it must update again.
4. Repeat to at least 20 external changes; at least 19 must be reflected within 2 s.
5. Leave a healthchecked container running; confirm idle CPU stays flat (exec/health events are
   filtered).

### 5. Theme switch while visible (US3, SC-004)

1. Note the palette, radius, and the surface opacity.
2. Run `omarchy theme set <other-theme>` and start a stopwatch at the change notification.
3. Expect a fully repainted card within 1 s: recolored, radius updated, same live opacity, no restart,
   no blank frame, no unreadable text.
4. Repeat for `hyprctl keyword decoration:active_opacity 0.85` and
   `hyprctl keyword decoration:blur:enabled true`; the card follows the same single opacity value.
5. Repeat to at least 10 changes.

### 6. Docker down, permission denied, and generic error (US3, SC-009, SC-016)

Daemon down:

```bash
sudo systemctl stop docker
```

With the card visible, expect the daemon-down state with guidance and no action controls. Start Docker
again (`sudo systemctl start docker`) and confirm automatic recovery without restarting the card.

Permission denied (use a non-`docker`-group test account, or the fixture):

```bash
MOCK_DOCKER=1 MOCK_SCENARIO=permission-denied qs -p ~/.config/quickshell/docker-card
```

Expect a distinct state, guidance, and no usable action controls.

Generic error:

```bash
MOCK_DOCKER=1 MOCK_SCENARIO=generic qs -p ~/.config/quickshell/docker-card
```

Expect `ErrorBanner` with a plain-language message and a retry control. Activate retry with the
failure still present: the banner remains and the card stays usable. Remove the failure (switch to
`populated` or restore the failing read), activate retry, and confirm the banner clears and the
affected section repopulates. Run the retry check 10 times.

### 7. Placement, click-through, and single instance (FR-031–033, SC-013)

1. Set a distinctive `anchor`, `marginX`, `marginY`, `width`, and `height`; restart the shell and
   confirm the card renders exactly there.
2. Maximize a window; it must use the full work area, proving the card reserves no space.
3. Click a window visible just outside the card bounds; the click must reach that window.
4. Confirm there is no show/hide control, IPC call, keybinding, top-bar entry, or second card. Run
   `qs list -a` (or `pgrep -af 'qs -p .*docker-card'`) and confirm one instance.

### 8. Scaling (SC-014)

At 100%, 150%, and 200% monitor scale, verify rows, badges, and controls are not clipped or
overlapping. Font sizes come from the theme; no manual scale math is used.

### 9. Idle cost (SC-006)

1. Leave the card visible with no Docker activity for 5 minutes.
2. Run `pidstat -p $(pgrep -f 'qs -p .*docker-card') 1 30` (or `top`).
3. Expect <1% CPU and no recurring process churn beyond the single `docker events` child.

### 10. Malformed and slow input (SC-012)

```bash
MOCK_DOCKER=1 MOCK_SCENARIO=malformed qs -p ~/.config/quickshell/docker-card
MOCK_DOCKER=1 MOCK_SCENARIO=delayed qs -p ~/.config/quickshell/docker-card
```

- Malformed: the truncated row is dropped and counted; the tab still renders.
- Delayed: the row shows pending, the UI stays responsive, and the action resolves or times out into
  a row error rather than an endless spinner.

### 11. Focused keyboard behavior (FR-004, Constitution VII v2.0.0)

The card is passive; keyboard focus is acquired only by clicking the card, and only for the search
field. While focused, Left/Right (or Ctrl+Tab) switch tabs, the search field accepts typing, and
Escape releases focus.

1. Click the card; confirm keyboard focus lands on the search field and not elsewhere.
2. Press Left/Right (or Ctrl+Tab); confirm the tab switches with a visible focus indicator.
3. Type in the focused search field; confirm filtering applies to the active tab.
4. Press Escape; confirm focus returns to the desktop and the card visibility is unchanged.

## Troubleshooting

| Symptom | Check |
|---|---|
| Card not visible | `qs -p` logs; confirm `settings.json` anchor/margins place it on screen; confirm the configured `screenName` exists |
| Empty tabs with no error | `docker ps` works in the same session; check that `docker info` exits 0 |
| Permission state | `id -nG` contains `docker`, or rootless `DOCKER_HOST` is set for the session |
| Theme looks default | `~/.local/state/omarchy/current/theme/colors.toml` exists; `omarchy theme current` |
| Blur missing | `hyprctl getoption decoration:blur:enabled` is true and `layerrule = blur, dockbar` is set |
| Two cards | A stale `qs` is still running: `pgrep -af 'qs -p .*docker-card'`, then stop the stale process |
