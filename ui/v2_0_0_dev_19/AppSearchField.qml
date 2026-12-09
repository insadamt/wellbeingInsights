// Search keeps one editor instance and a separate, non-click-focus clear button.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets

FocusScope {
    id: root
    property alias text: editor.text
    property alias cursorPosition: editor.cursorPosition
    property string placeholderText: I18n.trFor("wellbeingInsights", "Search apps")
    property bool outlined: false
    property bool showClearButton: true
    property int controlHeight: 40
    property int cornerRadius: outlined ? 22 : 10
    readonly property string accessibleName: placeholderText
    readonly property bool inputFocused: editor.activeFocus
    signal accepted()

    implicitHeight: controlHeight
    implicitWidth: 200
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    function forceActiveFocus() { editor.forceActiveFocus(); }
    function getActiveFocus() { return editor.activeFocus; }
    function focusSearch() { editor.forceActiveFocus(); editor.selectAll(); }
    function insertText(value) { editor.insert(editor.cursorPosition, value); }
    function clear() { editor.clear(); }

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: root.outlined ? "transparent" : Theme.surfaceContainerHigh
        border.width: root.inputFocused ? 2 : 1
        border.color: root.inputFocused ? Theme.primary : Theme.withAlpha(Theme.surfaceText, root.outlined ? 0.28 : 0.18)
    }
    DIcon {
        id: searchIcon
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        name: "search"
        size: Theme.iconSizeSmall
        color: Theme.withAlpha(Theme.surfaceText, 0.62)
    }
    T.TextField {
        id: editor
        anchors.left: searchIcon.right
        anchors.leftMargin: Theme.spacingS
        anchors.right: parent.right
        anchors.rightMargin: clearButton.visible ? clearButton.width + Theme.spacingS : 12
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        padding: 0
        focus: true
        focusPolicy: Qt.StrongFocus
        font.pixelSize: Theme.fontSizeMedium
        color: Theme.surfaceText
        selectionColor: Theme.primary
        selectedTextColor: Theme.onPrimary
        selectByMouse: true
        clip: true
        verticalAlignment: TextInput.AlignVCenter
        Accessible.name: root.accessibleName
        onAccepted: root.accepted()
        Keys.onEscapePressed: event => {
            if (text.length > 0) {
                clear();
                event.accepted = true;
            } else {
                event.accepted = false;
            }
        }
        StyledText {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            text: root.placeholderText
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
            elide: Text.ElideRight
            visible: editor.text === "" && !editor.inputMethodComposing
            Accessible.ignored: true
        }
    }
    DActionButton {
        id: clearButton
        objectName: "clearButton"
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        buttonSize: 30
        iconSize: Theme.iconSizeSmall
        iconName: "close"
        focus: false
        focusPolicy: Qt.TabFocus
        visible: root.showClearButton && root.text.length > 0
        tooltipText: I18n.trFor("wellbeingInsights", "Clear search")
        Accessible.name: tooltipText
        onClicked: { editor.clear(); editor.forceActiveFocus(); }
    }
}
