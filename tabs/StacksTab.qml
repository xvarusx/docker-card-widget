import QtQuick
import "../services"
import "../components"

// StacksTab: US2 — start-all/stop-all a whole Compose stack.
// Reads DockerService.stacks model; controls driven by Stack.startAllowed/stopAllowed (FR-008, FR-009, FR-010).
Item {
    id: root
    readonly property string tabId: "stacks"
    signal tabActivated()
    signal countChanged(int count)

    property var model: DockerService.stacks
    property string query: ""
    property int visibleCount: 0

    ListModel {
        id: filteredModel
    }

    function rebuild() {
        filteredModel.clear()
        if (!model) return
        var q = root.query.toLowerCase().trim()
        for (var i = 0; i < model.count; ++i) {
            var r = model.get(i)
            var match = true
            if (q.length > 0) {
                var haystack = ((r.name || "")).toLowerCase()
                match = (haystack.indexOf(q) !== -1)
            }
            if (match) {
                filteredModel.append(r)
            }
        }
        root.visibleCount = filteredModel.count
        root.countChanged(filteredModel.count)
    }

    Component.onCompleted: {
        rebuild()
        root.tabActivated()
    }
    Connections {
        target: model
        function onCountChanged() { root.rebuild() }
    }

    Column {
        anchors.fill: parent
        spacing: 0

        SearchField {
            id: search
            width: parent.width
            enabled: model.count > 0
            placeholder: "Filter stacks…"
            onQueryChanged: { root.query = search.query; root.rebuild() }
            onEscapePressed: { search.input.focus = false }
        }

        Rectangle {
            id: listBg
            anchors.fill: parent
            color: Theme.background
            layer.enabled: true

            ListView {
                id: list
                anchors.fill: parent
                model: filteredModel
                delegate: ResourceRow {
                    width: list.width
                    tab: "stacks"
                    readOnly: false
                    resource: modelData
                    onAction: function(action, targetId) {
                        if (action === "start") DockerService.startStack(targetId)
                        else if (action === "stop") DockerService.stopStack(targetId)
                    }
                    rowHeight: Theme.spacingXl * 4
                }
                clip: true
                spacing: Theme.spacingXs
            }
        }

        EmptyState {
            id: empty
            anchors.fill: listBg
            tab: "stacks"
            query: root.query
            visibleCount: root.visibleCount
            visible: (filteredModel.count === 0 && model.count === 0)
        }

        EmptyState {
            id: noMatch
            anchors.fill: listBg
            tab: "stacks"
            query: root.query
            visibleCount: root.visibleCount
            visible: (filteredModel.count === 0 && model.count > 0 && root.query.trim().length > 0)
        }
    }

}
