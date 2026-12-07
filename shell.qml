import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "services"
import "components"

Scope {
    id: root

    // Placement settings (screenName, anchor, marginX/Y, cardWidth/Height) — read once at startup.
    Settings { id: settings }

    // Live theme + Hyprland appearance singleton (colors, radius, surfaceAlpha, blur, typography).
    Theme { id: theme }

    // Sole Docker access singleton (models, availability, four-method mutation surface).
    DockerService { id: dockerService }

    // The one always-visible card. No IpcHandler, no show/hide/toggle, no keybinding (Principle X, FR-033).
    DockerCard {
        id: card
        settings: settings
        theme: theme
        dockerService: dockerService
    }
}
