import QtQuick
import Quickshell
import "../services"
import "."

// ResourceRow — shared row shell for all five tabs.
// resource: variant model row   tab: stacks|containers|images|networks|volumes
// readOnly: bool   action(string action): callback   rowHeight: int
// Hover state, ElideRight truncation on ALL text, error slot, read-only mode.
// Uses StatusDot and ActionButton internally.
Item {
    id: root
    property var theme
    property var theme
    property var resource: null
    property string tab: "containers"
    property bool readOnly: false
    property int rowHeight: root.theme.spacingLg * 5
    signal action(string action, string targetId)

    readonly property bool isContainer: tab === "containers"
    readonly property bool isStack: tab === "stacks"
    readonly property bool isReadOnlyTab: tab === "images" || tab === "networks" || tab === "volumes" || readOnly

    // ------------------------------------------------------------------ fields
    readonly property string rName: resource ? (resource.name || "") : ""
    readonly property string rImage: resource ? (resource.image || "") : ""
    readonly property string rState: resource ? (resource.state || "") : ""
    readonly property string rStatusText: resource ? (resource.statusText || "") : ""
    readonly property string rPortsText: resource ? (resource.portsText || "none") : ""
    readonly property string rAvailableAction: resource ? (resource.availableAction || "none") : ""
    readonly property string rPendingAction: resource ? (resource.pendingAction || "") : ""
    readonly property string rActionError: resource ? (resource.actionError || "") : ""
    readonly property bool rStartAllowed: resource ? Boolean(resource.startAllowed) : false
    readonly property bool rStopAllowed: resource ? Boolean(resource.stopAllowed) : false
    readonly property int rServiceCount: resource ? Number(resource.serviceCount) : 0
    readonly property int rRunningCount: resource ? Number(resource.runningCount) : 0
    readonly property string rRepository: resource ? (resource.repository || "") : ""
    readonly property string rTag: resource ? (resource.tag || "") : ""
    readonly property string rDisplayName: resource ? (resource.displayName || "") : ""
    readonly property string rSize: resource ? (resource.size || "") : ""
    readonly property string rCreatedAt: resource ? (resource.createdAt || "") : ""
    readonly property bool rInUse: resource ? Boolean(resource.inUse) : false
    readonly property int rContainerCount: resource ? Number(resource.containerCount) : 0
    readonly property string rDriver: resource ? (resource.driver || "") : ""
    readonly property string rScope: resource ? (resource.scope || "") : ""
    readonly property int rAttachedCount: resource ? Number(resource.attachedCount) : 0
    readonly property string rMountpoint: resource ? (resource.mountpoint || "") : ""

    // Aggregate status dot label for stacks.
    readonly property string stackAggregateLabel:
        rState === "running" ? qsTr("All services running")
        : rState === "stopped" ? qsTr("All services stopped")
        : qsTr("Some services running")

    // ------------------------------------------------------------------ layout
    height: root.rowHeight
    width: parent.width

    readonly property bool hoverEnabled: !root.isReadOnlyTab
    property bool hovered: false

    // Status dot (left)
    StatusDot {
        id: rowDot
        theme: root.theme
        theme: root.theme
        state: isStack ? rState : rState
        label: isStack ? (rName + " " + stackAggregateLabel)
                : isContainer ? (rName + " " + rStatusText)
                : rName
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
    }

    // Main text band (middle), between dot and actions/error.
    Item {
        id: textBand
        anchors.left: rowDot.right
        anchors.right: actions.x > 0 ? actions.left : parent.right
        anchors.verticalCenter: parent.verticalCenter
        readonly property real bandWidth: (actions.x > 0 ? actions.left : parent.width)
                                         - rowDot.right - root.theme.spacingSm

        Row {
            id: textRow
            anchors.fill: parent
            spacing: root.theme.spacingXs
            // Per-tab text fields; each elides right within its equal share of the band.
            Repeater {
                model: root.isStack ? stackFields : (root.isReadOnlyTab ? readOnlyFields : containerFields)
                delegate: Text {
                    text: modelData
                    elide: Text.ElideRight
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.fontSizeBody
                    color: errorVisible && index === model.count - 1 ? root.theme.urgent : root.theme.foreground
                    width: textBand.bandWidth / Math.max(1, model.count)
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

    readonly property var containerFields: [
        rName, rImage, rStatusText, rPortsText
    ]
    readonly property var stackFields: [
        rName, rRunningCount + " of " + rServiceCount + " services running"
    ]
    readonly property var readOnlyFields: (function() {
        if (tab === "images") return [rDisplayName, rSize, rCreatedAt, rInUse ? qsTr("in use") : qsTr("unused")];
        if (tab === "networks") return [rName, rDriver, rScope, rAttachedCount + " attached"];
        if (tab === "volumes") return [rName, rDriver, rMountpoint, rInUse ? qsTr("in use") : qsTr("unused")];
        return [rName];
    })()

    readonly property bool errorVisible: rActionError.length > 0

    // Error slot (right of text band, left of actions) — short plain-language error.
    Text {
        id: errorText
        text: rActionError
        elide: Text.ElideRight
        font.family: root.theme.fontFamily
        font.pixelSize: root.theme.fontSizeCaption
        color: root.theme.urgent
        visible: errorVisible
        anchors.right: actions.x > 0 ? actions.left : parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: errorVisible ? textBand.bandWidth : 0
    }

    // Action area (right)
    Row {
        id: actions
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.theme.spacingXs
        visible: !root.isReadOnlyTab
        width: (function() {
            if (root.isReadOnlyTab) return 0;
            var n = 0;
            if (root.isContainer) n = 1;
            else if (root.isStack) {
                if (rStartAllowed) n += 1;
                if (rStopAllowed) n += 1;
            }
            return n * (root.theme.spacingLg * 2) + Math.max(0, n - 1) * root.theme.spacingXs;
        })()

        // Container: single action button driven by availableAction.
        ActionButton {
            id: containerAction
            visible: root.isContainer && rAvailableAction !== "none"
            action: rAvailableAction
            pending: rPendingAction.length > 0
            accessibleName: rAvailableAction === "start" ? qsTr("Start %1").arg(rName)
                           : qsTr("Stop %1").arg(rName)
            onTriggered: root.action(rAvailableAction, resource ? (resource.id || "") : "")
            enabled: rPendingAction.length === 0
        }

        // Stack: start-all and/or stop-all.
        ActionButton {
            id: stackStart
            visible: root.isStack && rStartAllowed
            action: "start"
            pending: rPendingAction === "start"
            accessibleName: qsTr("Start all services in %1").arg(rName)
            onTriggered: root.action("start", resource ? (resource.name || resource.id || "") : "")
            enabled: rPendingAction !== "start"
        }
        ActionButton {
            id: stackStop
            visible: root.isStack && rStopAllowed
            action: "stop"
            pending: rPendingAction === "stop"
            accessibleName: qsTr("Stop all services in %1").arg(rName)
            onTriggered: root.action("stop", resource ? (resource.name || resource.id || "") : "")
            enabled: rPendingAction !== "stop"
        }
    }

    // Hover state (shared row shell).
    Rectangle {
        id: hoverFill
        anchors.fill: parent
        color: hovered ? root.theme.accent : "transparent"
        opacity: hovered ? 0.06 : 0
        layer.enabled: true
        Behavior on opacity { PropertyAnimation { duration: 120 } }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        // This area exists only to paint row hover feedback. It must never
        // accept pointer buttons: doing so places it above ActionButton's
        // MouseArea and swallows start/stop clicks.
        acceptedButtons: Qt.NoButton
        enabled: !root.isReadOnlyTab
        onEntered: root.hovered = true
        onExited: root.hovered = false
    }
}
