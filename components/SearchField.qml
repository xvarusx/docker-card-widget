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

    readonly property int implicitHeight: root.theme.spacingXl * 4
    readonly property int implicitWidth: root.theme.spacingLg * 14

    TextInput {
        id: textInput
        anchors.fill: parent
        text: root.query
        // placeholderText not supported in this Qt version; using display text overlay
        enabled: root.enabled
        focus: false // click-granted only
        selectByMouse: false

        font.family: root.theme.fontFamily
        font.pixelSize: root.theme.fontSizeBody
        color: root.theme.foreground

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
        radius: root.theme.radius
        color: root.theme.surface
        border.color: textInput.focus ? root.theme.accent : root.theme.border
        border.width: textInput.focus ? 2 : 1
        layer.enabled: true
    }

    Text {
        id: inputText
        anchors.fill: parent
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.theme.spacingSm
        anchors.rightMargin: root.theme.spacingSm
        text: textInput.displayText
        font.family: root.theme.fontFamily
        font.pixelSize: root.theme.fontSizeBody
        color: textInput.focus ? root.theme.foreground : root.theme.muted
        elide: Text.ElideRight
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
