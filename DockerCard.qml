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
// Persistent "MOCK" badge when DockerService.mode === "mock".
// Subtle "live updates paused" footer when !DockerService.streamConnected (clears on reconnect).
PanelWindow {
    id: cardWindow
    property var settings

    WlrLayershell.namespace: "dockbar"
    WlrLayershell.layer: WlrLayershell.Bottom
    WlrLayershell.exclusiveZone: 0
    focusable: false

    width: settings.cardWidth
    height: settings.cardHeight

    // Resolve the target screen from Settings.screenName (empty => primary/first screen).
    readonly property var targetScreen: {
        var name = settings && typeof settings.screenName === "string"
                ? settings.screenName.trim() : ""
        if (!name) {
            return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        }
        for (var i = 0; i < Quickshell.screens.length; ++i) {
            if (Quickshell.screens[i].name === name) {
                return Quickshell.screens[i]
            }
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    }

    // Absolute position from the anchored corner + margins.
    readonly property int posX: {
        if (!targetScreen) return 0
        var mx = settings.marginX
        var my = settings.marginY
        var w = settings.cardWidth
        var h = settings.cardHeight
        if (settings.anchor === "topLeft") return targetScreen.x + mx
        if (settings.anchor === "topRight") return targetScreen.x + targetScreen.width - w - mx
        if (settings.anchor === "bottomLeft") return targetScreen.x + mx
        if (settings.anchor === "bottomRight") return targetScreen.x + targetScreen.width - w - mx
        return targetScreen.x + mx
    }
    readonly property int posY: {
        if (!targetScreen) return 0
        var mx = settings.marginX
        var my = settings.marginY
        var w = settings.cardWidth
        var h = settings.cardHeight
        if (settings.anchor === "topLeft") return targetScreen.y + my
        if (settings.anchor === "topRight") return targetScreen.y + my
        if (settings.anchor === "bottomLeft") return targetScreen.y + targetScreen.height - h - my
        if (settings.anchor === "bottomRight") return targetScreen.y + targetScreen.height - h - my
        return targetScreen.y + my
    }

    x: posX
    y: posY

    readonly property string currentTab: "Stacks"
    property string _currentTabInternal: "Stacks"

    Item {
        id: content
        anchors.fill: parent

        // ---------------------------------------------------------------
        // Full-card states: loading / daemonDown / permissionDenied
        // ---------------------------------------------------------------
        Column {
            id: fullCardOverlay
            anchors.fill: parent
            visible: (DockerService.availability === "loading"
                      || DockerService.availability === "daemonDown"
                      || DockerService.availability === "permissionDenied")
            spacing: Theme.spacingMd

            Column {
                visible: DockerService.availability === "loading"
                anchors.centerIn: parent
                spacing: Theme.spacingSm
                Text {
                    text: "Loading Docker state…"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    color: Theme.foreground
                }
                Rectangle {
                    width: parent.width * 0.6
                    height: Theme.spacingXs
                    color: Theme.muted
                    radius: Theme.spacingXs
                }
            }

            Column {
                visible: DockerService.availability === "daemonDown"
                anchors.centerIn: parent
                spacing: Theme.spacingSm
                Text {
                    text: "Docker is not running"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTitle
                    color: Theme.foreground
                }
                Text {
                    text: "Start the Docker daemon to see container and stack status. The card recovers automatically."
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    color: Theme.muted
                    wrapMode: Text.WrapAnywhere
                    width: parent.width * 0.8
                    horizontalAlignment: Text.AlignHCenter
                }
            }

            Column {
                visible: DockerService.availability === "permissionDenied"
                anchors.centerIn: parent
                spacing: Theme.spacingSm
                Text {
                    text: "Permission denied"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTitle
                    color: Theme.foreground
                }
                Text {
                    text: "You cannot access the Docker daemon. Add your user to the docker group or use rootless Docker. Start/stop controls are not presented."
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    color: Theme.muted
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
            visible: (DockerService.availability === "available"
                      || DockerService.availability === "error")
            spacing: 0

            TabBar {
                id: tabBar
                width: parent.width
                height: Theme.spacingXl * 5
                onTabChanged: { cardWindow._currentTabInternal = tab }
            }

            // Generic error banner above intact tab content (FR-036).
            ErrorBanner {
                id: errorBanner
                width: parent.width
                visible: DockerService.availability === "error"
                           && DockerService.availabilityError !== null
                onRetry: DockerService.retryLastRead()
            }

            // Five tabs stacked; only the active one visible.
            Item {
                id: tabContainer
                width: parent.width
                height: parent.height - tabBar.height - footer.height

                StacksTab {
                    id: stacksTab
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Stacks"
                    onCountChanged: { tabBar.setTabCount("Stacks", count) }
                }
                ImagesTab {
                    id: imagesTab
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Images"
                    onCountChanged: { tabBar.setTabCount("Images", count) }
                }
                ContainersTab {
                    id: containersTab
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Containers"
                    onCountChanged: { tabBar.setTabCount("Containers", count) }
                }
                NetworksTab {
                    id: networksTab
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Networks"
                    onCountChanged: { tabBar.setTabCount("Networks", count) }
                }
                VolumesTab {
                    id: volumesTab
                    anchors.fill: parent
                    visible: cardWindow._currentTabInternal === "Volumes"
                    onCountChanged: { tabBar.setTabCount("Volumes", count) }
                }
            }

            // Footer: MOCK badge + "live updates paused" indicator.
            Rectangle {
                id: footer
                width: parent.width
                height: Theme.spacingXl * 3
                color: Theme.surface
                border.color: Theme.border
                border.width: 1

                Row {
                    anchors.centerIn: parent
                    spacing: Theme.spacingMd

                    Text {
                        text: "MOCK"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption
                        color: Theme.urgent
                        visible: DockerService.mode === "mock"
                    }

                    Text {
                        text: "live updates paused"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption
                        color: Theme.muted
                        visible: !DockerService.streamConnected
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
