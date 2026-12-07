import QtQuick
import "../components"

// StacksTab: US2 — start-all/stop-all a whole Compose stack.
// Reads dockerService.stacks model; controls driven by Stack.startAllowed/stopAllowed (FR-008, FR-009, FR-010).
Item {
    id: root
    readonly property string tabId: "stacks"
    signal tabActivated()
    signal countChanged(int count)

    property var dockerService
    property var theme
    property var model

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

    function updateModel() {
        root.model = (dockerService && dockerService.stacks) ? dockerService.stacks : null
        rebuild()
    }

    Component.onCompleted: {
        updateModel()
        root.tabActivated()
    }

    // Update model when dockerService becomes available or changes
    onDockerServiceChanged: updateModel()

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
            placeholder: "Filter stacks…"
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
                    tab: "stacks"
                    readOnly: false
                    resource: modelData
                    onAction: function(action, targetId) {
                        if (action === "start") dockerService.startStack(targetId)
                        else if (action === "stop") dockerService.stopStack(targetId)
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
            tab: "stacks"
            query: root.query
            visibleCount: root.visibleCount
            visible: (filteredModel.count === 0 && model.count === 0)
        }

        EmptyState {
            id: noMatch
            theme: root.theme
            anchors.fill: listBg
            tab: "stacks"
            query: root.query
            visibleCount: root.visibleCount
            visible: (filteredModel.count === 0 && model.count > 0 && root.query.trim().length > 0)
        }
    }

}
