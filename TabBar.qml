import QtQuick
import "services"

// TabBar: canonical tab strip with count badges and focused-mode keyboard switching.
// currentTab: string — one of Stacks, Images, Containers, Networks, Volumes
// tabChanged(string): emitted when the active tab changes
// tabCounts: variant map of tab -> visible count
Item {
    id: root
    property var theme
    property var theme
    readonly property string currentTab: "Stacks"
    property string _currentTabInternal: "Stacks"
    signal tabChanged(string tab)
    readonly property var tabCounts: ({ Stacks: 0, Images: 0, Containers: 0, Networks: 0, Volumes: 0 })

    readonly property var tabOrder: ["Stacks", "Images", "Containers", "Networks", "Volumes"]

    property int tabHeight: root.theme.spacingXl * 5
    property int spacing: root.theme.spacingXs

    Row {
        id: tabRow
        anchors.fill: parent
        spacing: root.spacing

        Repeater {
            model: root.tabOrder
            delegate: Rectangle {
                id: tabBtn
                radius: root.theme.radius
                color: (root._currentTabInternal === modelData) ? root.theme.surface : "transparent"
                border.color: (root._currentTabInternal === modelData) ? root.theme.accent : root.theme.border
                border.width: (root._currentTabInternal === modelData) ? 2 : 1
                height: root.tabHeight
                width: parent.width / root.tabOrder.length
                layer.enabled: true

                Column {
                    anchors.centerIn: parent
                    spacing: root.theme.spacingXs

                    Text {
                        text: modelData
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.fontSizeCaption
                        color: (root._currentTabInternal === modelData) ? root.theme.foreground : root.theme.muted
                        elide: Text.ElideRight
                    }
                    Text {
                        text: root.tabCounts[modelData] !== undefined ? String(root.tabCounts[modelData]) : "0"
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.fontSizeCaption
                        color: (root._currentTabInternal === modelData) ? root.theme.accent : root.theme.muted
                        elide: Text.ElideRight
                    }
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
                    anchors.margins: -root.theme.spacingXs
                    radius: root.theme.radius + root.theme.spacingXs
                    border.color: (root._currentTabInternal === modelData && root._keyboardFocused) ? root.theme.accent : "transparent"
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
        root.tabCounts[tab] = count
    }
}
