import QtQuick
import Quickshell
import "../services"

// EmptyState — per-tab empty and no-match copy.
// tab: stacks|containers|images|networks|volumes   query: string   visibleCount: int
// Genuine empty: "No stacks", "No images", "No containers", "No networks", "No volumes".
// Filter matches nothing: distinct "No matching <tab>" copy. Search remains visible.
Item {
    id: root
    property var theme
    property string tab: "containers"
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

    readonly property bool empty: visibleCount === 0
    readonly property bool filtered: query.length > 0
    readonly property bool show: empty

    readonly property string emptyLabel: (function() {
        switch (tab) {
        case "stacks": return qsTr("No stacks");
        case "images": return qsTr("No images");
        case "containers": return qsTr("No containers");
        case "networks": return qsTr("No networks");
        case "volumes": return qsTr("No volumes");
        default: return qsTr("No items");
        }
    })()
    readonly property string noMatchLabel: (function() {
        switch (tab) {
        case "stacks": return qsTr("No matching stacks");
        case "images": return qsTr("No matching images");
        case "containers": return qsTr("No matching containers");
        case "networks": return qsTr("No matching networks");
        case "volumes": return qsTr("No matching volumes");
        default: return qsTr("No matching items");
        }
    })()

    readonly property string displayText: filtered ? noMatchLabel : emptyLabel

    implicitWidth: root.effectiveTheme.spacingLg * 12
    implicitHeight: root.effectiveTheme.spacingLg * 6

    Text {
        id: emptyText
        text: root.displayText
        elide: Text.ElideRight
        font.family: root.effectiveTheme.fontFamily
        font.pixelSize: root.effectiveTheme.fontSizeBody
        color: root.effectiveTheme.muted
        anchors.centerIn: parent
        visible: root.show
    }

    Accessible.name: root.displayText
    Accessible.role: Accessible.StaticText
}
