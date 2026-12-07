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
    property var theme
    property var error: null
    signal retry

    readonly property bool hasVisibleError: error !== null && error.retryAvailable !== false

    implicitWidth: parent.width
    implicitHeight: root.theme.spacingLg * 4

    Row {
        id: banner
        anchors.fill: parent
        anchors.margins: root.theme.spacingSm
        spacing: root.theme.spacingSm
        visible: root.hasVisibleError

        Rectangle {
            id: icon
            width: root.theme.spacingSm
            height: root.theme.spacingSm
            radius: root.theme.spacingSm / 2
            color: root.theme.urgent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: messageText
            text: error ? error.message : ""
            elide: Text.ElideRight
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.fontSizeBody
            color: root.theme.foreground
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: operationText
            text: error && error.operation ? "(" + error.operation + ")" : ""
            elide: Text.ElideRight
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.fontSizeCaption
            color: root.theme.muted
            anchors.verticalCenter: parent.verticalCenter
        }

        // Retry control — re-runs the failed read via DockerService.retryLastRead().
        Item {
            id: retryControl
            width: root.theme.spacingLg * 5
            height: root.theme.spacingSm * 3
            anchors.verticalCenter: parent.verticalCenter
            visible: error && error.retryAvailable

            Rectangle {
                id: retryBg
                anchors.fill: parent
                radius: root.theme.radius
                color: mouse.pressed ? root.theme.border : (mouse.containsMouse ? root.theme.accent : "transparent")
                border.color: root.theme.accent
                border.width: root.theme.spacingXs / 4
            }
            Text {
                text: qsTr("Retry")
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.fontSizeCaption
                color: root.theme.accent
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
