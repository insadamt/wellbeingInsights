// Search in the toolbar: one editor that widens while it is in use. Escape clears it first, then leaves it.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Ink.js" as Ink

FocusScope {
    id: root
    property alias text: editor.text
    property string placeholder: I18n.trFor("wellbeingInsights", "Search")
    property real restWidth: Theme.fontSizeMedium * 11
    property real openWidth: Theme.fontSizeMedium * 15
    // A form field keeps its width; a toolbar field grows while it is in use.
    property bool grows: true
    readonly property bool inputFocused: editor.activeFocus
    signal accepted()
    implicitWidth: grows && (inputFocused || text !== "") ? openWidth : restWidth
    implicitHeight: Theme.buttonHeightXS + 2
    Behavior on implicitWidth { enabled: root.visible && !DCommon.Style.reduceMotion; Settle { quick: true } }

    function getActiveFocus() { return editor.activeFocus; }
    function focusSearch() { editor.forceActiveFocus(); editor.selectAll(); }
    function clear() { editor.clear(); }

    Rectangle {
        anchors.fill: parent
        radius: Math.min(height / 2, Theme.cornerRadius)
        color: Theme.withAlpha(Theme.surfaceText, editorHover.hovered || root.inputFocused ? Ink.raised : 0)
        border.width: root.inputFocused ? Theme.outlineWidthFocused : Theme.outlineWidth
        border.color: root.inputFocused ? Theme.primary : Theme.withAlpha(Theme.surfaceText, Ink.strongLine * 0.8)
        HoverHandler { id: editorHover; cursorShape: Qt.IBeamCursor }
        TapHandler { onTapped: editor.forceActiveFocus() }
    }
    DIcon {
        id: glyph
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingM - 2
        anchors.verticalCenter: parent.verticalCenter
        name: "search"
        size: Theme.iconSizeSmall
        color: Theme.withAlpha(Theme.surfaceText, root.inputFocused ? 1 : Ink.secondary)
    }
    T.TextField {
        id: editor
        anchors.left: glyph.right
        anchors.leftMargin: Theme.spacingXS + 2
        anchors.right: clear.visible ? clear.left : parent.right
        anchors.rightMargin: clear.visible ? 0 : Theme.spacingM
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        padding: 0
        focus: true
        focusPolicy: Qt.StrongFocus
        font.pixelSize: Theme.fontSizeSmall + 1
        font.family: hint.font.family
        color: Theme.surfaceText
        selectionColor: Theme.primary
        selectedTextColor: Theme.onPrimary
        selectByMouse: true
        clip: true
        verticalAlignment: TextInput.AlignVCenter
        Accessible.name: root.placeholder
        onAccepted: root.accepted()
        Keys.onEscapePressed: event => {
            event.accepted = text.length > 0;
            if (text.length > 0) clear();
        }
        Caption {
            id: hint
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            text: root.placeholder
            font.pixelSize: Theme.fontSizeSmall + 1
            visible: editor.text === "" && !editor.inputMethodComposing
            Accessible.ignored: true
        }
    }
    DActionButton {
        id: clear
        objectName: "clearButton"
        anchors.right: parent.right
        anchors.rightMargin: 3
        anchors.verticalCenter: parent.verticalCenter
        buttonSize: Theme.buttonHeightXXS
        iconSize: Theme.iconSizeSmall
        iconName: "close"
        focusPolicy: Qt.TabFocus
        visible: root.text.length > 0
        Accessible.name: I18n.trFor("wellbeingInsights", "Clear search")
        onClicked: { editor.clear(); editor.forceActiveFocus(); }
    }
}
