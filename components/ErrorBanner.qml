import QtQuick
import Quickshell
import "../services"

// ErrorBanner — generic error state (FR-036).
// error: AvailabilityError {message, operation, retryAvailable}   onRetry: callback
// Renders message + operation above intact tab content; retry invokes DockerService.retryLastRead().
// Visible only in the generic "error" availability state.
Item {
    id: root
    property var error: null
    signal retry

    readonly property bool hasVisibleError: error !== null && error.retryAvailable !== false

    implicitWidth: parent.width
    implicitHeight: Theme.spacingLg * 4

    Row {
        id: banner
        anchors.fill: parent
        anchors.margins: Theme.spacingSm
        spacing: Theme.spacingSm
        visible: root.hasVisibleError

        Rectangle {
            id: icon
            width: Theme.spacingSm
            height: Theme.spacingSm
            radius: Theme.spacingSm / 2
            color: Theme.urgent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: messageText
            text: error ? error.message : ""
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody
            color: Theme.foreground
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: operationText
            text: error && error.operation ? "(" + error.operation + ")" : ""
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption
            color: Theme.muted
            anchors.verticalCenter: parent.verticalCenter
        }

        // Retry control — re-runs the failed read via DockerService.retryLastRead().
        Item {
            id: retryControl
            width: Theme.spacingLg * 5
            height: Theme.spacingSm * 3
            anchors.verticalCenter: parent.verticalCenter
            visible: error && error.retryAvailable

            Rectangle {
                id: retryBg
                anchors.fill: parent
                radius: Theme.radius
                color: mouse.pressed ? Theme.border : (mouse.containsMouse ? Theme.accent : "transparent")
                border.color: Theme.accent
                border.width: Theme.spacingXs / 4
            }
            Text {
                text: qsTr("Retry")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption
                color: Theme.accent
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
