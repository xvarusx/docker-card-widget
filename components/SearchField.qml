import QtQuick
import "../services"

// SearchField — the ONLY keyboard-focusable control in the card (FR-004).
// query: string (read-write, retained per tab)
// enabled: bool — visible and disabled when active tab has zero items
// placeholder: string
// searchQueryChanged(string): emitted when the user types
// escapePressed: emitted when Escape is pressed (caller releases focus)
// setQuery(q): externally set the query (keeps text in sync)
// input: the inner TextInput (for caller focus management)
Item {
    id: root
    property var theme
    property string query: ""
    property bool enabled: true
    property string placeholder: qsTr("Search…")
    signal searchQueryChanged(string query)
    signal escapePressed
    property var textInputRef: textInput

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

    readonly property int implicitHeight: root.effectiveTheme.spacingXl * 4
    readonly property int implicitWidth: root.effectiveTheme.spacingLg * 14
    height: implicitHeight
    clip: true

    TextInput {
        id: textInput
        anchors.fill: parent
        anchors.leftMargin: root.effectiveTheme.spacingXl * 3
        anchors.rightMargin: root.effectiveTheme.spacingMd
        text: root.query
        // placeholderText not supported in this Qt version; using display text overlay
        enabled: root.enabled
        focus: false // click-granted only
        selectByMouse: false

        font.family: root.effectiveTheme.fontFamily
        font.pixelSize: root.effectiveTheme.fontSizeBody
        color: root.effectiveTheme.foreground

        // Bidirectional query binding.
        onTextEdited: {
            root.query = text
            root.searchQueryChanged(text)
        }
        onTextChanged: {
            if (text !== root.query) {
                root.query = text
                root.searchQueryChanged(text)
            }
        }

        Keys.onPressed: {
            if (event.key === Qt.Key_Escape) {
                event.accepted = true
                root.escapePressed()
                textInput.focus = false
            }
        }
    }

    Rectangle {
        id: inputBg
        anchors.fill: parent
        radius: root.effectiveTheme.radius
        color: root.effectiveTheme.surface
        border.color: textInput.focus ? root.effectiveTheme.accent : root.effectiveTheme.border
        border.width: textInput.focus ? 2 : 1
        layer.enabled: true
    }

    Canvas {
        id: searchIcon
        width: root.effectiveTheme.spacingMd * 2
        height: width
        anchors.left: parent.left
        anchors.leftMargin: root.effectiveTheme.spacingMd + root.effectiveTheme.spacingSm
        anchors.verticalCenter: parent.verticalCenter
        opacity: 0.8
        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.strokeStyle = root.effectiveTheme.muted
            ctx.lineWidth = 1.4
            ctx.beginPath()
            ctx.arc(width * 0.43, height * 0.43, width * 0.25, 0, Math.PI * 2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(width * 0.62, height * 0.62)
            ctx.lineTo(width * 0.82, height * 0.82)
            ctx.stroke()
        }
        Component.onCompleted: requestPaint()
    }

    Text {
        id: inputText
        anchors.fill: parent
        anchors.leftMargin: root.effectiveTheme.spacingXl * 3
        anchors.rightMargin: root.effectiveTheme.spacingMd
        text: textInput.displayText.length > 0 ? textInput.displayText : root.placeholder
        font.family: root.effectiveTheme.fontFamily
        font.pixelSize: root.effectiveTheme.fontSizeBody
        color: textInput.displayText.length > 0 ? root.effectiveTheme.foreground : root.effectiveTheme.muted
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    // Click grants focus to the search field (click-granted focus, FR-004).
    MouseArea {
        id: clickFocus
        anchors.fill: parent
        enabled: root.enabled
        onClicked: {
            if (root.enabled) {
                textInput.focus = true
            }
        }
    }

    // Externally set the query (keeps inner text in sync).
    function setQuery(q) {
        if (root.query !== q) {
            root.query = q
            textInput.text = q
        }
    }

    Accessible.name: root.placeholder
    Accessible.role: Accessible.Search
}
