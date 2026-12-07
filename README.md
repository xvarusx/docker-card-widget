# Docker Card Widget

A standalone Docker dashboard card for **Quickshell on Omarchy/Hyprland**. It stays visible on the desktop as a small layer-shell panel and gives you a quick view of local Docker resources without turning into a Docker administration interface.

The widget is intended to live under `~/.config/quickshell`. It is **not** an Omarchy top-bar plugin, top-bar menu, or popup.

## Features

### Five resource tabs

| Tab | What it shows | Available actions |
|---|---|---|
| **Stacks** | Docker Compose projects and running/total service counts | Start or stop the stack |
| **Containers** | Container name, image, state, status/uptime, and ports | Start or stop the container |
| **Images** | Image repository, tag, size, creation time, and usage | Read-only |
| **Networks** | Network name, driver, scope, and attached-container count | Read-only |
| **Volumes** | Volume name, driver, mount point, and usage | Read-only |

The only user-triggered Docker operations are **start** and **stop**:

- A stopped container has a green play action; a running container has a red square stop action.
- A stack can be started or stopped. For a mixed stack, the relevant action applies only to services that need that transition.
- Images, networks, and volumes are inventory views. They have no mutation controls.
- There are no controls for creating, deleting, pruning, pulling, building, restarting, or executing commands in Docker resources.

### Desktop and theme integration

- Always-visible card on the Hyprland **Bottom** layer, with no top-bar integration, popup, show/hide toggle, or reserved exclusive zone.
- Configurable monitor, corner, margins, width, and height.
- Reads palette colors from the active Omarchy theme's `colors.toml`.
- Reads rounding, active opacity, and blur-enabled state from Hyprland using `hyprctl`.
- Uses Qt's system palette as a fallback if the Omarchy theme file is unavailable.
- Theme and compositor changes are applied while the card is running.
- The card does not edit your Hyprland configuration. For blur, add the documented layer rule below.

### Docker behavior

- One Quickshell singleton owns Docker CLI access and the command allowlist.
- Docker commands are launched asynchronously; the UI does not wait on the Docker CLI.
- Docker events drive live updates, with a slower reconciliation fallback if the event stream is unhealthy.
- Daemon-down, permission-denied, loading, empty, and read-error states are represented in the UI.
- Start/stop actions show pending and error states and avoid duplicate requests while an action is pending.
- Fixture mode lets you exercise the UI without a running Docker daemon.

## Requirements

- Omarchy on Arch Linux with Hyprland.
- [Quickshell](https://quickshell.org/) 0.3 or newer.
- Docker CLI and the Docker Compose plugin.
- Access to the local Docker daemon (for example, rootless Docker or membership in the `docker` group).
- `hyprctl` available in the Hyprland session for live compositor appearance settings.

No additional language runtime, package manager, database, or background service is required by the widget.

Check the environment:

```bash
qs --version
docker version
docker compose version
hyprctl -j getoption decoration:rounding
hyprctl -j getoption decoration:active_opacity
```

## Installation

Clone the repository into your Quickshell configuration directory:

```bash
mkdir -p ~/.config/quickshell
git clone https://github.com/xvarusx/docker-card-widget.git \
  ~/.config/quickshell/docker-card
```

Run it directly:

```bash
qs -p ~/.config/quickshell/docker-card
```

The card appears immediately at its configured position. The first run creates a `settings.json` beside `shell.qml` using the default settings.

### Start it at login

You can give the configuration a short name with a symlink:

```bash
ln -sfn ~/.config/quickshell/docker-card ~/.config/quickshell/dockbar
```

Then launch it from your existing Quickshell/Hyprland autostart setup:

```bash
qs -c dockbar -d
```

Do not add a keybinding to show or hide the card; it is designed to remain visible.

## Configuration

Edit `~/.config/quickshell/docker-card/settings.json`:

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

| Setting | Description |
|---|---|
| `screenName` | Exact monitor name from `hyprctl monitors -j`. Empty uses the primary/first screen. |
| `anchor` | `topLeft`, `topRight`, `bottomLeft`, or `bottomRight`. |
| `marginX` | Horizontal distance from the selected corner, in logical pixels. |
| `marginY` | Vertical distance from the selected corner, in logical pixels. |
| `width` | Card width in logical pixels. |
| `height` | Card height in logical pixels. |

An example is also provided in [settings.example.json](settings.example.json). Invalid values fall back to defaults.

### Optional Hyprland blur

To let Hyprland blur the card surface, add this to your Hyprland configuration:

```ini
layerrule = blur, dockbar
```

Hyprland controls the actual blur effect. The widget reads the compositor's blur setting but does not modify your compositor configuration. Without this layer rule, the card still uses the live active-opacity value but will not receive this blur rule.

## Development and fixture mode

You can run the widget without Docker by enabling its fixture mode:

```bash
MOCK_DOCKER=1 MOCK_SCENARIO=populated qs -p ~/.config/quickshell/docker-card
```

A persistent `MOCK` indicator distinguishes fixture data from live Docker data.

Available scenarios:

| `MOCK_SCENARIO` | Purpose |
|---|---|
| `populated` | Populated resource lists, scripted events, and simulated start/stop |
| `empty` | Empty containers, stacks, images, networks, and volumes |
| `malformed` | Malformed container JSON alongside valid fixture rows |
| `delayed` | Delayed actions for checking pending and timeout behavior |
| `daemon-down` | Simulates an unavailable Docker daemon |
| `permission-denied` | Simulates Docker socket permission errors |
| `generic` | Simulates a read failure and retry flow |

For example:

```bash
MOCK_DOCKER=1 MOCK_SCENARIO=permission-denied \
  qs -p ~/.config/quickshell/docker-card
```

### Repository layout

```text
.
├── shell.qml
├── DockerCard.qml
├── Settings.qml
├── settings.example.json
├── components/
├── services/
│   ├── DockerService.qml
│   └── Theme.qml
├── tabs/
│   ├── StacksTab.qml
│   ├── ContainersTab.qml
│   ├── ImagesTab.qml
│   ├── NetworksTab.qml
│   └── VolumesTab.qml
├── fixtures/
├── tests/
└── specs/
```

Run the Docker command allowlist guard from the repository root:

```bash
./tests/allowlist-guard.sh
```

For full manual verification steps—including real Docker start/stop checks, Compose stacks, theme changes, daemon errors, scaling, and idle resource usage—see [the development quickstart](specs/001-dockbar-card/quickstart.md).

## Safety model

The widget is deliberately narrow in scope:

1. All Docker CLI access is centralized in `services/DockerService.qml`.
2. Docker commands are built as argument arrays; no shell command string is used.
3. Container and Compose project identifiers are validated before actions are run.
4. The service exposes only container/stack start and stop methods for mutations.
5. Images, networks, and volumes are read-only.
6. The UI does not provide a generic Docker command, terminal, or resource-management interface.

If Docker access is unavailable, fix the daemon or user permissions in your system session; the widget does not attempt to change system permissions.

## Troubleshooting

| Symptom | What to check |
|---|---|
| Card does not appear | Run the `qs -p` command in a terminal and inspect its output. Check the configured monitor, anchor, margins, width, and height. |
| Resource lists are empty | Run `docker ps -a`, `docker images`, and `docker compose ls -a` in the same user session. |
| Docker daemon unavailable | Check that the Docker daemon is running and that the current session can access it. |
| Permission denied | Check `id -nG` for Docker group membership, or verify your rootless Docker environment. Log in again after changing group membership. |
| Theme colors use system defaults | Check that `~/.local/state/omarchy/current/theme/colors.toml` exists and is readable. |
| Blur is missing | Check `hyprctl -j getoption decoration:blur:enabled` and the `layerrule = blur, dockbar` rule. |
| Two cards appear | Check for an older Quickshell process/configuration still running before launching another instance. |

## Project specifications

The Spec Kit documentation is maintained in [`specs/`](specs/), including the project constitution, feature specification, implementation plan, contracts, task breakdown, and verification checklist.

## License

See [LICENSE](LICENSE) for the project's license.
