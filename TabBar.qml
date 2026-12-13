import QtQuick
import "services"

// TabBar: canonical tab strip with count badges and focused-mode keyboard switching.
// currentTab: string — one of Stacks, Images, Containers, Networks, Volumes
// tabChanged(string): emitted when the active tab changes
// tabCounts: variant map of tab -> visible count
Item {
    id: root
    property var theme
    readonly property string currentTab: "Stacks"
    property string _currentTabInternal: "Stacks"
    signal tabChanged(string tab)
    property var tabCounts: (function() { return { Stacks: 0, Images: 0, Containers: 0, Networks: 0, Volumes: 0 }; })()

    readonly property var tabOrder: ["Stacks", "Images", "Containers", "Networks", "Volumes"]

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

    property int tabHeight: root.effectiveTheme.spacingXl * 6
    property int spacing: root.effectiveTheme.spacingSm

    Row {
        id: tabRow
        anchors.fill: parent
        spacing: root.spacing

        Repeater {
            model: root.tabOrder
            delegate: Rectangle {
                id: tabBtn
                readonly property bool active: root._currentTabInternal === modelData
                radius: root.effectiveTheme.radius
                color: active ? root.effectiveTheme.surface
                     : tabMouse.hovered ? Qt.rgba(root.effectiveTheme.surface.r, root.effectiveTheme.surface.g, root.effectiveTheme.surface.b, 0.55)
                     : "transparent"
                border.width: 0
                height: root.tabHeight
                width: (parent.width - (root.tabOrder.length - 1) * root.spacing) / root.tabOrder.length

                Column {
                    anchors.centerIn: parent
                    spacing: root.effectiveTheme.spacingXs

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData
                        font.family: root.effectiveTheme.fontFamily
                        font.pixelSize: root.effectiveTheme.fontSizeCaption
                        font.bold: tabBtn.active
                        color: tabBtn.active ? root.effectiveTheme.foreground : root.effectiveTheme.muted
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: countLabel.implicitWidth + root.effectiveTheme.spacingMd * 2
                        height: countLabel.implicitHeight + root.effectiveTheme.spacingXs
                        radius: height / 2
                        color: tabBtn.active ? Qt.rgba(root.effectiveTheme.accent.r, root.effectiveTheme.accent.g, root.effectiveTheme.accent.b, 0.15) : root.effectiveTheme.surface

                        Text {
                            id: countLabel
                            anchors.centerIn: parent
                            text: root.tabCounts[modelData] !== undefined ? String(root.tabCounts[modelData]) : "0"
                            font.family: root.effectiveTheme.fontFamily
                            font.pixelSize: root.effectiveTheme.fontSizeCaption
                            color: tabBtn.active ? root.effectiveTheme.foreground : root.effectiveTheme.muted
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: root.effectiveTheme.spacingLg
                    anchors.rightMargin: root.effectiveTheme.spacingLg
                    anchors.bottom: parent.bottom
                    height: root.effectiveTheme.spacingXs
                    radius: height / 2
                    color: root.effectiveTheme.accent
                    visible: tabBtn.active
                }

                MouseArea {
                    id: tabMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    property bool hovered: false
                    onEntered: tabMouse.hovered = true
                    onExited: tabMouse.hovered = false
                    onClicked: {
                        if (root._currentTabInternal !== modelData) {
                            root._currentTabInternal = modelData
                            root.tabChanged(modelData)
                        }
                    }
                }

                // Visible focus indicator for the keyboard-selected tab.
                Rectangle {
                    id: focusRing
                    anchors.fill: parent
                    anchors.margins: -root.effectiveTheme.spacingXs
                    radius: root.effectiveTheme.radius + root.effectiveTheme.spacingXs
                    border.color: (root._currentTabInternal === modelData && root._keyboardFocused) ? root.effectiveTheme.accent : "transparent"
                    border.width: 2
                    color: "transparent"
                }
            }
        }
    }

    property bool _keyboardFocused: false

    // Focused-mode keyboard: Left/Right or Ctrl+Tab switch tabs, wrapping modulo 5 (FR-004, Constitution VII).
    Keys.onPressed: {
        if (event.key === Qt.Key_Left) {
            event.accepted = true
            root._keyboardFocused = true
            var idx = root.tabOrder.indexOf(root._currentTabInternal)
            var next = (idx - 1 + root.tabOrder.length) % root.tabOrder.length
            root._currentTabInternal = root.tabOrder[next]
            root.tabChanged(root.tabOrder[next])
        } else if (event.key === Qt.Key_Right) {
            event.accepted = true
            root._keyboardFocused = true
            var idx = root.tabOrder.indexOf(root._currentTabInternal)
            var next = (idx + 1) % root.tabOrder.length
            root._currentTabInternal = root.tabOrder[next]
            root.tabChanged(root.tabOrder[next])
        } else if (event.key === Qt.Key_Tab && event.modifiers & Qt.ControlModifier) {
            event.accepted = true
            root._keyboardFocused = true
            var idx = root.tabOrder.indexOf(root._currentTabInternal)
            var next = (idx + 1) % root.tabOrder.length
            root._currentTabInternal = root.tabOrder[next]
            root.tabChanged(root.tabOrder[next])
        } else if (event.key === Qt.Key_Backtab && event.modifiers & Qt.ControlModifier) {
            event.accepted = true
            root._keyboardFocused = true
            var idx = root.tabOrder.indexOf(root._currentTabInternal)
            var next = (idx - 1 + root.tabOrder.length) % root.tabOrder.length
            root._currentTabInternal = root.tabOrder[next]
            root.tabChanged(root.tabOrder[next])
        }
    }

    function setCurrentTab(tab) {
        if (root._currentTabInternal !== tab && root.tabOrder.indexOf(tab) !== -1) {
            root._currentTabInternal = tab
            root.tabChanged(tab)
        }
    }

    function selectPreviousTab() {
        var idx = root.tabOrder.indexOf(root._currentTabInternal)
        var next = (idx - 1 + root.tabOrder.length) % root.tabOrder.length
        root.setCurrentTab(root.tabOrder[next])
    }

    function selectNextTab() {
        var idx = root.tabOrder.indexOf(root._currentTabInternal)
        var next = (idx + 1) % root.tabOrder.length
        root.setCurrentTab(root.tabOrder[next])
    }

    function setTabCount(tab, count) {
        var newCounts = {}
        for (var k in root.tabCounts) {
            newCounts[k] = root.tabCounts[k]
        }
        newCounts[tab] = count
        root.tabCounts = newCounts
    }
}
