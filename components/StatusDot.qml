import QtQuick
import Quickshell
import "../services"

// StatusDot — shape + color status cue (never color alone).
// state: created | running | paused | restarting | exited | dead | removing | unknown
//        | stack aggregate: running | stopped | partial
Item {
    id: root
    property var theme
    property string state: "unknown"
    property string label: ""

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
            warning: "#d29922",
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

    property int dotSize: root.effectiveTheme.spacingMd

    readonly property bool isRunning: state === "running"
    readonly property bool isStopped: state === "created" || state === "exited"
    readonly property bool isPartial: state === "partial"
    readonly property bool isPaused: state === "paused"
    readonly property bool isRestarting: state === "restarting"
    readonly property bool isDead: state === "dead"
    readonly property bool isRemoving: state === "removing"

    // Base container sized to hold the dot and any overlay shape.
    implicitWidth: dotSize
    implicitHeight: dotSize

    Rectangle {
        id: dot
        width: root.dotSize
        height: root.dotSize
        radius: root.dotSize / 2
        color: root.isRunning ? root.effectiveTheme.startColor
                : root.isStopped ? "transparent"
                : root.isPaused ? root.effectiveTheme.warning
                : root.isDead ? root.effectiveTheme.urgent
                : root.isRemoving ? root.effectiveTheme.muted
                : root.isRestarting ? root.effectiveTheme.accent
                : root.effectiveTheme.muted
        border.color: root.isStopped ? root.effectiveTheme.muted : color
        border.width: root.isStopped ? root.effectiveTheme.spacingXs / 2 : 0
        anchors.centerIn: parent

        // Restarting: spinning arc cue around the dot (shape + motion).
        Item {
            id: restartSpinner
            width: root.dotSize * 1.6
            height: root.dotSize * 1.6
            anchors.centerIn: parent
            opacity: root.isRestarting ? 1 : 0
            RotationAnimator {
                target: restartSpinner
                duration: 1000
                running: root.isRestarting
            }
            Rectangle {
                width: root.dotSize / 5
                height: root.dotSize * 0.6
                radius: root.dotSize / 10
                color: root.effectiveTheme.accent
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }

        // Dead: X overlay (distinct shape from the circle).
        Item {
            id: deadMark
            width: root.dotSize
            height: root.dotSize
            anchors.centerIn: parent
            opacity: root.isDead ? 1 : 0
            Rectangle {
                width: root.dotSize / 6
                height: root.dotSize
                radius: root.dotSize / 12
                color: root.effectiveTheme.urgent
                anchors.centerIn: parent
                rotation: 45
            }
            Rectangle {
                width: root.dotSize / 6
                height: root.dotSize
                radius: root.dotSize / 12
                color: root.effectiveTheme.urgent
                anchors.centerIn: parent
                rotation: -45
            }
        }

        // Removing: horizontal dash overlay inside the circle.
        Item {
            id: removeDash
            width: root.dotSize * 0.6
            height: root.dotSize / 6
            anchors.centerIn: parent
            opacity: root.isRemoving ? 1 : 0
            Rectangle {
                width: parent.width
                height: parent.height
                radius: parent.height / 2
                color: root.effectiveTheme.muted
                anchors.centerIn: parent
            }
        }

        // Partial: half-filled semicircle (stack aggregate + container partial).
        Rectangle {
            id: halfFill
            width: root.dotSize
            height: root.dotSize
            radius: root.dotSize / 2
            clip: true
            anchors.centerIn: parent
            opacity: root.isPartial ? 1 : 0
            color: "transparent"
            Rectangle {
                width: root.dotSize
                height: root.dotSize / 2
                color: root.theme.muted
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    Accessible.name: root.label
    Accessible.role: Accessible.Status
}
