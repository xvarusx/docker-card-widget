import QtQuick
import Quickshell
import "../services"
import "."

// ResourceRow — shared, scannable row for all five resource tabs.
Item {
    id: root
    property var theme
    property var resource: null
    property string tab: "containers"
    property bool readOnly: false
    signal action(string action, string targetId)

    function _defaultTheme() {
        return {
            background: "#1e1e1e", surface: "#1e1e1e", border: "#333333",
            foreground: "#ffffff", muted: "#888888", urgent: "#f85149",
            startColor: "#2ea043", stopColor: "#f85149", accent: "#0078d4",
            warning: "#d29922", radius: 8, spacingXs: 2, spacingSm: 4,
            spacingMd: 6, spacingLg: 8, spacingXl: 10, fontFamily: "monospace",
            fontSizeCaption: 10, fontSizeBody: 12, fontSizeTitle: 14
        }
    }

    readonly property var effectiveTheme: theme || _defaultTheme()
    property int rowHeight: root.effectiveTheme.spacingXl * 8 + root.effectiveTheme.spacingLg

    readonly property bool isContainer: tab === "containers"
    readonly property bool isStack: tab === "stacks"
    readonly property bool isReadOnlyTab: tab === "images" || tab === "networks" || tab === "volumes" || readOnly

    readonly property string rName: resource ? (resource.name || "") : ""
    readonly property string rImage: resource ? (resource.image || "") : ""
    readonly property string rId: resource ? (resource.id || "").slice(0, 12) : ""
    readonly property string rState: resource ? (resource.state || "") : ""
    readonly property string rStatusText: resource ? (resource.statusText || "") : ""
    readonly property string rRunningFor: resource ? (resource.runningFor || "") : ""
    readonly property string rPortsText: resource ? (resource.portsText || "none") : ""
    readonly property string rAvailableAction: resource ? (resource.availableAction || "none") : ""
    readonly property string rPendingAction: resource ? (resource.pendingAction || "") : ""
    readonly property string rActionError: resource ? (resource.actionError || "") : ""
    readonly property bool rStartAllowed: resource ? Boolean(resource.startAllowed) : false
    readonly property bool rStopAllowed: resource ? Boolean(resource.stopAllowed) : false
    readonly property int rServiceCount: resource ? Number(resource.serviceCount) : 0
    readonly property int rRunningCount: resource ? Number(resource.runningCount) : 0
    readonly property string rDisplayName: resource ? (resource.displayName || "") : ""
    readonly property string rSize: resource ? (resource.size || "") : ""
    readonly property string rCreatedAt: resource ? (resource.createdAt || "") : ""
    readonly property bool rInUse: resource ? Boolean(resource.inUse) : false
    readonly property int rContainerCount: resource ? Number(resource.containerCount) : 0
    readonly property string rDriver: resource ? (resource.driver || "") : ""
    readonly property string rScope: resource ? (resource.scope || "") : ""
    readonly property int rAttachedCount: resource ? Number(resource.attachedCount) : 0
    readonly property string rMountpoint: resource ? (resource.mountpoint || "") : ""
    readonly property string rConfigFiles: resource ? (resource.configFiles || "") : ""
    readonly property bool rFileAvailable: resource ? Boolean(resource.fileAvailable) : false

    function joinParts(parts) {
        var present = []
        for (var i = 0; i < parts.length; ++i) {
            if (parts[i] !== undefined && parts[i] !== null && String(parts[i]).length > 0)
                present.push(String(parts[i]))
        }
        return present.join("  ·  ")
    }

    readonly property string primaryText: tab === "images" ? rDisplayName : rName
    readonly property string secondaryText: {
        if (isContainer) return joinParts([rStatusText, rRunningFor])
        if (isStack) return rRunningCount + " of " + rServiceCount + " services running"
        if (tab === "images") return joinParts([rSize, rCreatedAt])
        if (tab === "networks") return joinParts([rDriver, rScope])
        if (tab === "volumes") return joinParts([rDriver, rInUse ? qsTr("in use") : qsTr("unused")])
        return ""
    }
    readonly property string tertiaryText: {
        if (errorVisible) return rActionError
        if (isContainer) return joinParts([rId ? "#" + rId : "", rImage, rPortsText !== "none" ? rPortsText : ""])
        if (isStack) return rConfigFiles.length > 0 ? rConfigFiles : qsTr("Compose file unavailable")
        if (tab === "images") return rContainerCount + (rContainerCount === 1 ? qsTr(" container") : qsTr(" containers"))
        if (tab === "networks") return rAttachedCount + (rAttachedCount === 1 ? qsTr(" container attached") : qsTr(" containers attached"))
        if (tab === "volumes") return rMountpoint
        return ""
    }
    readonly property string stateText: {
        if (isContainer || isStack) return rState
        if (tab === "networks") return rAttachedCount > 0 ? qsTr("active") : qsTr("unused")
        return rInUse ? qsTr("in use") : qsTr("unused")
    }
    readonly property color stateColor: {
        if (errorVisible) return effectiveTheme.urgent
        if (rState === "running") return effectiveTheme.startColor
        if (rState === "exited" || rState === "created" || rState === "dead") return effectiveTheme.stopColor
        if (rState === "partial") return effectiveTheme.accent
        if (rState === "paused" || rState === "restarting") return effectiveTheme.accent
        if (isReadOnlyTab && rInUse) return effectiveTheme.startColor
        return effectiveTheme.muted
    }
    readonly property bool errorVisible: rActionError.length > 0
    readonly property string stackAggregateLabel:
        rState === "running" ? qsTr("All services running")
        : rState === "stopped" ? qsTr("All services stopped")
        : qsTr("Some services running")

    height: root.rowHeight
    width: parent.width

    Rectangle {
        id: hoverFill
        anchors.fill: parent
        color: root.effectiveTheme.accent
        opacity: hoverArea.containsMouse ? 0.07 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }

    StatusDot {
        id: rowDot
        theme: root.effectiveTheme
        dotSize: root.effectiveTheme.spacingLg
        state: rState
        label: isStack ? (rName + " " + stackAggregateLabel)
                : isContainer ? (rName + " " + rStatusText)
                : primaryText
        anchors.left: parent.left
        anchors.leftMargin: root.effectiveTheme.spacingLg
        anchors.top: parent.top
        anchors.topMargin: root.effectiveTheme.spacingLg
    }

    Item {
        id: textBand
        anchors.left: rowDot.right
        anchors.leftMargin: root.effectiveTheme.spacingLg
        anchors.right: actions.left
        anchors.rightMargin: root.effectiveTheme.spacingLg
        anchors.top: parent.top
        anchors.topMargin: root.effectiveTheme.spacingMd
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.effectiveTheme.spacingMd

        Column {
            anchors.fill: parent
            spacing: root.effectiveTheme.spacingSm

            Item {
                width: parent.width
                height: primaryLabel.implicitHeight

                Text {
                    id: primaryLabel
                    anchors.left: parent.left
                    anchors.right: stateBadge.visible ? stateBadge.left : parent.right
                    anchors.rightMargin: stateBadge.visible ? root.effectiveTheme.spacingMd : 0
                    text: root.primaryText
                    elide: Text.ElideRight
                    font.family: root.effectiveTheme.fontFamily
                    font.pixelSize: root.effectiveTheme.fontSizeBody
                    font.bold: true
                    color: root.effectiveTheme.foreground
                    verticalAlignment: Text.AlignVCenter
                }

                Rectangle {
                    id: stateBadge
                    anchors.right: parent.right
                    width: stateLabel.implicitWidth + root.effectiveTheme.spacingMd * 2
                    height: primaryLabel.implicitHeight + root.effectiveTheme.spacingXs
                    radius: height / 2
                    visible: root.stateText.length > 0
                    color: Qt.rgba(root.stateColor.r, root.stateColor.g, root.stateColor.b, 0.13)

                    Text {
                        id: stateLabel
                        anchors.centerIn: parent
                        text: root.stateText
                        font.family: root.effectiveTheme.fontFamily
                        font.pixelSize: root.effectiveTheme.fontSizeCaption
                        font.capitalization: Font.Capitalize
                        color: root.effectiveTheme.foreground
                    }
                }
            }

            Text {
                width: parent.width
                text: root.secondaryText
                visible: text.length > 0
                elide: Text.ElideRight
                font.family: root.effectiveTheme.fontFamily
                font.pixelSize: root.effectiveTheme.fontSizeBody
                color: root.effectiveTheme.muted
            }

            Text {
                width: parent.width
                text: root.tertiaryText
                visible: text.length > 0
                elide: Text.ElideRight
                font.family: root.effectiveTheme.fontFamily
                font.pixelSize: root.effectiveTheme.fontSizeCaption
                color: root.errorVisible ? root.effectiveTheme.urgent : root.effectiveTheme.muted
            }
        }
    }

    Row {
        id: actions
        anchors.right: parent.right
        anchors.rightMargin: root.effectiveTheme.spacingLg
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.effectiveTheme.spacingMd
        visible: !root.isReadOnlyTab
        width: implicitWidth

        ActionButton {
            id: containerAction
            theme: root.effectiveTheme
            visible: root.isContainer && rAvailableAction !== "none"
            action: rAvailableAction
            pending: rPendingAction.length > 0
            accessibleName: rAvailableAction === "start" ? qsTr("Start %1").arg(rName)
                           : qsTr("Stop %1").arg(rName)
            onTriggered: root.action(rAvailableAction, resource ? (resource.id || "") : "")
            enabled: rPendingAction.length === 0
        }

        ActionButton {
            id: stackStart
            theme: root.effectiveTheme
            visible: root.isStack && rStartAllowed
            action: "start"
            pending: rPendingAction === "start"
            accessibleName: qsTr("Start all services in %1").arg(rName)
            onTriggered: root.action("start", resource ? (resource.name || resource.id || "") : "")
            enabled: rPendingAction !== "start"
        }
        ActionButton {
            id: stackStop
            theme: root.effectiveTheme
            visible: root.isStack && rStopAllowed
            action: "stop"
            pending: rPendingAction === "stop"
            accessibleName: qsTr("Stop all services in %1").arg(rName)
            onTriggered: root.action("stop", resource ? (resource.name || resource.id || "") : "")
            enabled: rPendingAction !== "stop"
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: root.effectiveTheme.spacingLg + root.effectiveTheme.spacingMd + root.effectiveTheme.spacingLg
        anchors.right: parent.right
        anchors.rightMargin: root.effectiveTheme.spacingLg
        anchors.bottom: parent.bottom
        height: 1
        color: root.effectiveTheme.border
        opacity: 0.35
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
