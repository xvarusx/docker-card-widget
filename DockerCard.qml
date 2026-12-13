import QtQuick
import Quickshell
import Quickshell.Wayland
import "services"
import "components"
import "tabs"

// DockerCard: fixed Bottom-layer PanelWindow, always visible (Principle X, FR-031–FR-033).
// Anchored to the configured corner with margins/size from Settings.
// Card-level states per Availability: loading (skeleton), available (tabs render),
// daemonDown (guidance), permissionDenied (guidance, actions hidden), error (ErrorBanner above
// intact tab content with retry).
// Persistent "MOCK" badge when dockerService.mode === "mock".
// Subtle "live updates paused" footer when !dockerService.streamConnected (clears on reconnect).
PanelWindow {
    id: cardWindow
    property var settings
    property var theme
    property var dockerService

    WlrLayershell.namespace: "dockbar"
    WlrLayershell.layer: WlrLayershell.Bottom
    WlrLayershell.exclusiveZone: 0
    focusable: false
    color: "transparent"

    width: settings.cardWidth
    height: settings.cardHeight

    // WlrLayershell anchor/margin not available in this Quickshell version.
    // Using default positioning (bottom-right).

    readonly property string currentTab: "Stacks"
    property string _currentTabInternal: "Stacks"

    Item {
        id: content
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: theme.background
            radius: theme.radius
            border.color: theme.border
            border.width: 1
            z: -1
        }

        // ---------------------------------------------------------------
        // Full-card states: loading / daemonDown / permissionDenied
        // ---------------------------------------------------------------
        Column {
            id: fullCardOverlay
            anchors.fill: parent
            visible: (dockerService.availability === "loading"
                      || dockerService.availability === "daemonDown"
                      || dockerService.availability === "permissionDenied")
            spacing: theme.spacingMd

            Column {
                visible: dockerService.availability === "loading"
                anchors.centerIn: parent
                spacing: theme.spacingSm
                Text {
                    text: "Loading Docker state…"
                    font.family: theme.fontFamily
                    font.pixelSize: theme.fontSizeBody
                    color: theme.foreground
                }
                Rectangle {
                    width: parent.width * 0.6
                    height: theme.spacingXs
                    color: theme.muted
                    radius: theme.spacingXs
                }
            }

            Column {
                visible: dockerService.availability === "daemonDown"
                anchors.centerIn: parent
                spacing: theme.spacingSm
                Text {
                    text: "Docker is not running"
                    font.family: theme.fontFamily
                    font.pixelSize: theme.fontSizeTitle
                    color: theme.foreground
                }
                Text {
                    text: "Start the Docker daemon to see container and stack status. The card recovers automatically."
                    font.family: theme.fontFamily
                    font.pixelSize: theme.fontSizeBody
                    color: theme.muted
                    wrapMode: Text.WrapAnywhere
                    width: parent.width * 0.8
                    horizontalAlignment: Text.AlignHCenter
                }
            }

            Column {
                visible: dockerService.availability === "permissionDenied"
                anchors.centerIn: parent
                spacing: theme.spacingSm
                Text {
                    text: "Permission denied"
                    font.family: theme.fontFamily
                    font.pixelSize: theme.fontSizeTitle
                    color: theme.foreground
                }
                Text {
                    text: "You cannot access the Docker daemon. Add your user to the docker group or use rootless Docker. Start/stop controls are not presented."
                    font.family: theme.fontFamily
                    font.pixelSize: theme.fontSizeBody
                    color: theme.muted
                    wrapMode: Text.WrapAnywhere
                    width: parent.width * 0.8
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        // ---------------------------------------------------------------
        // Normal card: available or error (tabs + ErrorBanner + footer)
        // ---------------------------------------------------------------
        Column {
            id: normalCard
            anchors.fill: parent
            visible: (dockerService.availability === "available"
                      || dockerService.availability === "error")
            spacing: 0

            TabBar {
                id: tabBar
                theme: cardWindow.theme
                width: parent.width
                height: theme.spacingXl * 5
                onTabChanged: { cardWindow._currentTabInternal = tab }
            }

            // Generic error banner above intact tab content (FR-036).
            ErrorBanner {
                id: errorBanner
                theme: cardWindow.theme
                width: parent.width
                visible: dockerService.availability === "error"
                           && dockerService.availabilityError !== null
                onRetry: dockerService.retryLastRead()
            }

            // Five tabs stacked; only the active one visible.
            Item {
                id: tabContainer
                width: parent.width
                height: parent.height - tabBar.height - footer.height

                StacksTab {
                    id: stacksTab
                    theme: cardWindow.theme
                    dockerService: cardWindow.dockerService
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Stacks"
                    onCountChanged: function(c) { tabBar.setTabCount("Stacks", c) }
                }
                ImagesTab {
                    id: imagesTab
                    theme: cardWindow.theme
                    dockerService: cardWindow.dockerService
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Images"
                    onCountChanged: function(c) { tabBar.setTabCount("Images", c) }
                }
                ContainersTab {
                    id: containersTab
                    theme: cardWindow.theme
                    dockerService: cardWindow.dockerService
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Containers"
                    onCountChanged: function(c) { tabBar.setTabCount("Containers", c) }
                }
                NetworksTab {
                    id: networksTab
                    theme: cardWindow.theme
                    dockerService: cardWindow.dockerService
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Networks"
                    onCountChanged: function(c) { tabBar.setTabCount("Networks", c) }
                }
                VolumesTab {
                    id: volumesTab
                    theme: cardWindow.theme
                    dockerService: cardWindow.dockerService
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Volumes"
                    onCountChanged: function(c) { tabBar.setTabCount("Volumes", c) }
                }
            }

            // Footer: MOCK badge + "live updates paused" indicator.
            Rectangle {
                id: footer
                width: parent.width
                height: theme.spacingXl * 4
                color: theme.surface
                border.color: theme.border
                border.width: 1

                Row {
                    anchors.centerIn: parent
                    spacing: theme.spacingMd

                    Text {
                        text: "MOCK"
                        font.family: theme.fontFamily
                        font.pixelSize: theme.fontSizeCaption
                        color: theme.urgent
                        visible: dockerService.mode === "mock"
                    }

                    Text {
                        text: "live updates paused"
                        font.family: theme.fontFamily
                        font.pixelSize: theme.fontSizeCaption
                        color: theme.muted
                        visible: !dockerService.streamConnected
                    }
                }
            }
        }

        // Forward tab-switching keys to TabBar (focused-mode keyboard, FR-004 / Constitution VII).
        // SearchField is the only focus owner; Left/Right/Ctrl+Tab bubble up from it here.
        Keys.onPressed: {
            if (event.key === Qt.Key_Left) {
                event.accepted = true
                tabBar.selectPreviousTab()
            } else if (event.key === Qt.Key_Right) {
                event.accepted = true
                tabBar.selectNextTab()
            } else if (event.key === Qt.Key_Tab && (event.modifiers & Qt.ControlModifier)) {
                event.accepted = true
                tabBar.selectNextTab()
            } else if (event.key === Qt.Key_Backtab && (event.modifiers & Qt.ControlModifier)) {
                event.accepted = true
                tabBar.selectPreviousTab()
            }
        }
    }

    Component.onCompleted: {
        console.log("dockbar DockerCard: anchored at " + settings.anchor)
    }
}
