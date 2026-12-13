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
    property string action: "none"
    onActionChanged: icon.requestPaint()
    onIsDisabledChanged: icon.requestPaint()
    property bool pending: false
    signal triggered()
    property string accessibleName: ""

    readonly property bool isStart: action === "start"
    readonly property bool isStop: action === "stop"
    readonly property bool isDisabled: action === "none" || pending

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

    property int size: root.effectiveTheme.spacingLg * 3 + root.effectiveTheme.spacingSm
    property int iconSize: root.effectiveTheme.spacingMd * 2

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
        radius: root.effectiveTheme.radius
        color: root.pressed ? root.effectiveTheme.border
             : root.hovered ? Qt.rgba(root.effectiveTheme.accent.r, root.effectiveTheme.accent.g, root.effectiveTheme.accent.b, 0.18)
             : root.effectiveTheme.surface
        border.color: root.focused || root.hovered ? root.effectiveTheme.accent
                   : root.isDisabled ? root.effectiveTheme.muted
                   : root.effectiveTheme.border
        border.width: root.focused ? root.effectiveTheme.spacingXs / 2
                   : root.isDisabled ? root.effectiveTheme.spacingXs / 4
                   : root.effectiveTheme.spacingXs / 4
        anchors.centerIn: parent
        Behavior on color { PropertyAnimation { duration: 120 } }
    }

    // Authored play/stop shapes; no font glyph dependency.
    Canvas {
        id: icon
        width: root.iconSize
        height: root.iconSize
        anchors.centerIn: parent
        opacity: root.pending ? 0 : 1
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.fillStyle = root.isDisabled ? root.effectiveTheme.muted
                          : root.isStart ? root.effectiveTheme.startColor
                          : root.effectiveTheme.stopColor
            ctx.beginPath()
            if (root.isStart) {
                ctx.moveTo(width * 0.24, height * 0.15)
                ctx.lineTo(width * 0.80, height * 0.50)
                ctx.lineTo(width * 0.24, height * 0.85)
                ctx.closePath()
            } else {
                ctx.rect(width * 0.18, height * 0.18, width * 0.64, height * 0.64)
            }
            ctx.fill()
        }
        Component.onCompleted: requestPaint()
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
            width: root.effectiveTheme.spacingXs / 2
            height: root.effectiveTheme.spacingSm
            radius: root.effectiveTheme.spacingXs / 4
            color: root.effectiveTheme.accent
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
        }
        Behavior on opacity { PropertyAnimation { duration: 120 } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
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
