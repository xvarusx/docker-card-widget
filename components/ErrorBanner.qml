import QtQuick
import Quickshell
import "../services"

// ErrorBanner — generic error state (FR-036).
// error: AvailabilityError {message, operation, retryAvailable}   onRetry: callback
// Renders message + operation above intact tab content; retry invokes DockerService.retryLastRead().
// Visible only in the generic "error" availability state.
Item {
    id: root
    property var theme
    property var error: null
    signal retry

    // Default theme values to avoid undefined during initial render
    function _defaultTheme() {
        return {
            background: "#1e1e1e",
            surface: "#1e1e1e",
            border: "#333333",
            foreground: "#ffffff",
            muted: "#888888",
            urgent: "#f85149",
            startColor: "#2ea043",
            stopColor: "#f85149",
            accent: "#0078d4",
            radius: 8,
            spacingXs: 2,
            spacingSm: 4,
            spacingMd: 6,
            spacingLg: 8,
            spacingXl: 10,
            fontFamily: "monospace",
            fontSizeCaption: 10,
            fontSizeBody: 12,
            fontSizeTitle: 14
        }
    }

    // Effective theme with fallback to defaults
    readonly property var effectiveTheme: theme || _defaultTheme()

    readonly property bool hasVisibleError: error !== null && error.retryAvailable !== false

    implicitWidth: parent.width
    implicitHeight: root.effectiveTheme.spacingLg * 4

    Row {
        id: banner
        anchors.fill: parent
        anchors.margins: root.effectiveTheme.spacingSm
        spacing: root.effectiveTheme.spacingSm
        visible: root.hasVisibleError

        Rectangle {
            id: icon
            width: root.effectiveTheme.spacingSm
            height: root.effectiveTheme.spacingSm
            radius: root.effectiveTheme.spacingSm / 2
            color: root.effectiveTheme.urgent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: messageText
            text: error ? error.message : ""
            elide: Text.ElideRight
            font.family: root.effectiveTheme.fontFamily
            font.pixelSize: root.effectiveTheme.fontSizeBody
            color: root.effectiveTheme.foreground
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: operationText
            text: error && error.operation ? "(" + error.operation + ")" : ""
            elide: Text.ElideRight
            font.family: root.effectiveTheme.fontFamily
            font.pixelSize: root.effectiveTheme.fontSizeCaption
            color: root.effectiveTheme.muted
            anchors.verticalCenter: parent.verticalCenter
        }

        // Retry control — re-runs the failed read via DockerService.retryLastRead().
        Item {
            id: retryControl
            width: root.effectiveTheme.spacingLg * 5
            height: root.effectiveTheme.spacingSm * 3
            anchors.verticalCenter: parent.verticalCenter
            visible: error && error.retryAvailable

            Rectangle {
                id: retryBg
                anchors.fill: parent
                radius: root.effectiveTheme.radius
                color: mouse.pressed ? root.effectiveTheme.border : (mouse.containsMouse ? root.effectiveTheme.accent : "transparent")
                border.color: root.effectiveTheme.accent
                border.width: root.effectiveTheme.spacingXs / 4
            }
            Text {
                text: qsTr("Retry")
                font.family: root.effectiveTheme.fontFamily
                font.pixelSize: root.effectiveTheme.fontSizeCaption
                color: root.effectiveTheme.accent
                anchors.centerIn: parent
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                onClicked: root.retry()
            }
        }
    }

    Accessible.name: error ? error.message : ""
    Accessible.role: Accessible.Alert
}
