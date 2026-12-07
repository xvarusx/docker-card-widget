import QtQuick
import Quickshell
import "../services"

// ActionButton — start (green play triangle) / stop (red square) control.
// action: "start" | "stop" | "none"   pending: bool   triggered() signal   accessibleName: string
// Distinct default / hover / pressed / focused / pending / disabled states (Constitution VII).
// Icon-only control: accessible label via accessibleName -> Accessible.name.
Item {
    id: root
    property string action: "none"
    property bool pending: false
    signal triggered()
    property string accessibleName: ""

    readonly property bool isStart: action === "start"
    readonly property bool isStop: action === "stop"
    readonly property bool isDisabled: action === "none" || pending

    property int size: Theme.spacingLg * 2
    property int iconSize: Theme.spacingSm * 2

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
        radius: Theme.radius
        color: root.isDisabled ? Theme.muted
             : root.pending ? Theme.surface
             : root.pressed ? Theme.border
             : root.focused ? Theme.border
             : root.hovered ? Theme.accent
             : "transparent"
        border.color: root.focused ? Theme.accent
                   : root.isDisabled ? Theme.muted
                   : Theme.border
        border.width: root.focused ? Theme.spacingXs / 2
                   : root.isDisabled ? Theme.spacingXs / 4
                   : Theme.spacingXs / 4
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
            color: root.isDisabled ? Theme.muted
                 : root.isStart ? Theme.startColor
                 : Theme.stopColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody * 1.3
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
            width: Theme.spacingXs / 2
            height: Theme.spacingSm
            radius: Theme.spacingXs / 4
            color: Theme.accent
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
    Accessible.enabled: !root.isDisabled
}
