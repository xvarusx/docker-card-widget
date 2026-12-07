import QtQuick
import Quickshell
import "../services"

// ActionButton — start (green play triangle) / stop (red square) control.
// action: "start" | "stop" | "none"   pending: bool   triggered() signal   accessibleName: string
// Distinct default / hover / pressed / focused / pending / disabled states (Constitution VII).
// Icon-only control: accessible label via accessibleName -> Accessible.name.
Item {
    id: root
    property var theme
    property var theme
    property string action: "none"
    property bool pending: false
    signal triggered()
    property string accessibleName: ""

    readonly property bool isStart: action === "start"
    readonly property bool isStop: action === "stop"
    readonly property bool isDisabled: action === "none" || pending

    property int size: root.theme.spacingLg * 2
    property int iconSize: root.theme.spacingSm * 2

    property bool hovered: false
    property bool pressed: false
    property bool focused: false

    implicitWidth: root.size
    implicitHeight: root.size

    // Background ring — distinct color per state (never color alone: shape carries meaning too).
    Rectangle {
        id: bg
        width: root.size
        height: root.size
        radius: root.theme.radius
        color: root.isDisabled ? root.theme.muted
             : root.pending ? root.theme.surface
             : root.pressed ? root.theme.border
             : root.focused ? root.theme.border
             : root.hovered ? root.theme.accent
             : "transparent"
        border.color: root.focused ? root.theme.accent
                   : root.isDisabled ? root.theme.muted
                   : root.theme.border
        border.width: root.focused ? root.theme.spacingXs / 2
                   : root.isDisabled ? root.theme.spacingXs / 4
                   : root.theme.spacingXs / 4
        anchors.centerIn: parent
        Behavior on color { PropertyAnimation { duration: 120 } }
    }

    // Icon: play triangle (▶) for start, square (■) for stop — shape + color, never color alone.
    Item {
        id: icon
        width: root.iconSize
        height: root.iconSize
        anchors.centerIn: parent
        opacity: root.pending ? 0 : 1
        Text {
            text: root.isStart ? "▶" : "■"
            color: root.isDisabled ? root.theme.muted
                 : root.isStart ? root.theme.startColor
                 : root.theme.stopColor
            font.family: root.theme.fontFamily
            font.pixelSize: root.theme.fontSizeBody * 1.3
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        Behavior on opacity { PropertyAnimation { duration: 120 } }
    }

    // Pending: rotating arc spinner replaces the icon; no artificial minimum display time (FR-015).
    Item {
        id: spinner
        width: root.size
        height: root.size
        anchors.centerIn: parent
        opacity: root.pending ? 1 : 0
        RotationAnimator {
            target: spinner
            duration: 900
            running: root.pending
        }
        Rectangle {
            width: root.theme.spacingXs / 2
            height: root.theme.spacingSm
            radius: root.theme.spacingXs / 4
            color: root.theme.accent
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
        }
        Behavior on opacity { PropertyAnimation { duration: 120 } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: !root.isDisabled
        onEntered: root.hovered = true
        onExited: root.hovered = false
        onPressed: root.pressed = true
        onReleased: root.pressed = false
        onClicked: root.triggered()
    }

    Accessible.name: root.accessibleName
    Accessible.role: Accessible.Button
}
