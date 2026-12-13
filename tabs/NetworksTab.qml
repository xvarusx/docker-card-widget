import QtQuick
import "../components"

// NetworksTab: US4 — read-only network inventory. No action controls (FR-012).
Item {
    id: root
    readonly property string tabId: "networks"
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
                var haystack = ((r.name || "") + " " + (r.driver || "")).toLowerCase()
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
        root.model = (dockerService && dockerService.networks) ? dockerService.networks : null
        rebuild()
    }

    Component.onCompleted: {
        updateModel()
        root.tabActivated()
    }
    onDockerServiceChanged: updateModel()

    function _connectModel() {
        if (root._modelCountChangedHandler) {
            try { model.countChanged.disconnect(root._modelCountChangedHandler) } catch (e) {}
        }
        if (model) {
            root._modelCountChangedHandler = function() { root.rebuild() }
            model.countChanged.connect(root._modelCountChangedHandler)
        }
    }
    property var _modelCountChangedHandler: null
    onModelChanged: _connectModel()
    Component.onDestruction: { if (root._modelCountChangedHandler && model) { try { model.countChanged.disconnect(root._modelCountChangedHandler) } catch (e) {} } }

    Item {
        anchors.fill: parent

        Column {
            id: content
            anchors.fill: parent
            spacing: 0

            SearchField {
                id: search
                theme: root.effectiveTheme
                width: parent.width
                enabled: model.count > 0
                placeholder: "Filter networks…"
                onQueryChanged: { root.query = search.query; root.rebuild() }
                onEscapePressed: { search.textInputRef.focus = false }
            }

            Rectangle {
                id: listBg
                width: parent.width
                height: parent.height - search.height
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
                    theme: root.effectiveTheme
                    width: list.width
                    tab: "networks"
                    readOnly: true
                    resource: {
                        return {
                            name: name,
                            driver: driver,
                            scope: scope,
                            attachedCount: attachedCount,
                            inUse: inUse
                        }
                    }
                }
                clip: true
                spacing: 0
                boundsBehavior: Flickable.StopAtBounds
            }
        }
    }

        EmptyState {
            id: empty
            theme: root.effectiveTheme
            anchors.fill: listBg
            tab: "networks"
            query: root.query
            visibleCount: root.visibleCount
            visible: (filteredModel.count === 0 && model.count === 0)
        }

        EmptyState {
            id: noMatch
            theme: root.effectiveTheme
            anchors.fill: listBg
            tab: "networks"
            query: root.query
            visibleCount: root.visibleCount
            visible: (filteredModel.count === 0 && model.count > 0 && root.query.trim().length > 0)
        }
    }
}
