import QtQuick
import "../components"

// ContainersTab: US1 — start/stop a single container.
// Reads dockerService.containers model; row controls driven by Container.availableAction (FR-006).
Item {
    id: root
    readonly property string tabId: "containers"
    signal tabActivated()
    signal countChanged(int count)

    property var dockerService
    property var theme
    property var model
    property string query: ""
    property int visibleCount: 0

    // Default theme values to avoid undefined during initial render
    function _defaultTheme() {
        return {
            background: "#1e1e1e",
            surface: "#1e1e1e",
            border: "#333333",
            foreground: "#ffffff",
            muted: "#888888",
            urgent: "#f85149",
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

    // Filtered proxy model.
    ListModel {
        id: filteredModel
    }

    // Rebuild filtered model on source change or query change.
    function rebuild() {
        filteredModel.clear()
        if (!model) return
        var q = root.query.toLowerCase().trim()
        for (var i = 0; i < model.count; ++i) {
            var r = model.get(i)
            var match = true
            if (q.length > 0) {
                var haystack = ((r.name || "") + " " + (r.image || "") + " " + (r.statusText || "") + " " + (r.portsText || "")).toLowerCase()
                match = (haystack.indexOf(q) !== -1)
            }
            if (match) {
                filteredModel.append(r)
            }
        }
        root.visibleCount = filteredModel.count
        root.countChanged(filteredModel.count)
    }

    function updateModel() {
        root.model = (dockerService && dockerService.containers) ? dockerService.containers : null
        rebuild()
    }

    Component.onCompleted: {
        updateModel()
        root.tabActivated()
    }
    onDockerServiceChanged: updateModel()

    // Watch the source model for changes.
    Connections {
        target: model
        function onCountChanged() { root.rebuild() }
    }

    Column {
        anchors.fill: parent
        spacing: 0

        SearchField {
            id: search
            theme: root.theme
            width: parent.width
            enabled: model.count > 0
            placeholder: "Filter containers…"
            onQueryChanged: { root.query = search.query; root.rebuild() }
            onEscapePressed: { search.textInputRef.focus = false }
        }

        Rectangle {
            id: listBg
            anchors.fill: parent
            color: effectiveTheme.background
            layer.enabled: true

            // Click anywhere on the list background to focus the search field (FR-004, quickstart scenario 11).
            MouseArea {
                anchors.fill: parent
                onClicked: search.textInputRef.focus = true
            }

            ListView {
                id: list
                anchors.fill: parent
                model: filteredModel
                delegate: ResourceRow {
                    theme: root.theme
                    width: list.width
                    tab: "containers"
                    readOnly: false
                    resource: modelData
                    onAction: function(action, targetId) {
                        if (action === "start") dockerService.startContainer(targetId)
                        else if (action === "stop") dockerService.stopContainer(targetId)
                    }
                    rowHeight: effectiveTheme.spacingXl * 4
                }
                clip: true
                spacing: effectiveTheme.spacingXs
            }
        }

        EmptyState {
            id: empty
            theme: root.theme
            anchors.fill: listBg
            tab: "containers"
            query: root.query
            visibleCount: root.visibleCount
            visible: (filteredModel.count === 0 && model.count === 0)
        }

        EmptyState {
            id: noMatch
            theme: root.theme
            anchors.fill: listBg
            tab: "containers"
            query: root.query
            visibleCount: root.visibleCount
            visible: (filteredModel.count === 0 && model.count > 0 && root.query.trim().length > 0)
        }
    }

}
