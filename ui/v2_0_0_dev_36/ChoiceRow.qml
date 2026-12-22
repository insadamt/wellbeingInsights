// One option of a list inside a sheet: icon, name and detail, with a radio mark, a check box, or an action at the end.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

T.AbstractButton {
    id: root
    property string detail: ""
    property string iconName: ""
    property var app: null
    property bool chosen: false
    // "one" draws a radio mark, "many" a check box, "" nothing.
    property string mode: "one"
    property string actionText: ""
    property bool selectable: mode !== ""
    signal actionRequested()
    width: parent?.width ?? 0
    height: Math.max(Theme.buttonHeightS + Theme.spacingS, copy.implicitHeight + Theme.spacingS * 2)
    hoverEnabled: true
    focusPolicy: selectable ? Qt.StrongFocus : Qt.NoFocus
    Accessible.role: mode === "many" ? Accessible.CheckBox : mode === "one" ? Accessible.RadioButton : Accessible.ListItem
    Accessible.name: text + (detail ? ", " + detail : "")
    Accessible.checkable: selectable
    Accessible.checked: chosen
    HoverHandler { enabled: root.selectable && root.enabled; cursorShape: Qt.PointingHandCursor }
    Rectangle {
        anchors.fill: parent
        radius: Theme.cornerRadius / 2
        color: Theme.withAlpha(Theme.surfaceText, root.selectable && root.down ? 0.12 : root.chosen ? Ink.raised : root.selectable && root.hovered ? Ink.hover : 0)
        FocusRing { visible: root.visualFocus }
    }
    Item {
        id: mark
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        width: root.app || root.iconName ? Theme.iconSize : 0
        height: Theme.iconSize
        Loader { anchors.fill: parent; active: root.app !== null; sourceComponent: ArchivedAppIcon { app: root.app; iconSize: Theme.iconSize } }
        DIcon { anchors.centerIn: parent; visible: root.app === null && root.iconName !== ""; name: root.iconName; size: Theme.iconSizeMedium; color: Theme.withAlpha(Theme.surfaceText, 0.85) }
    }
    Column {
        id: copy
        anchors.left: mark.right
        anchors.leftMargin: mark.width > 0 ? Theme.spacingM : 0
        anchors.right: trailing.left
        anchors.rightMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; text: root.text; textFormat: Text.PlainText; wrapMode: Text.NoWrap }
        Caption { width: parent.width; visible: root.detail !== ""; text: root.detail; textFormat: Text.PlainText }
    }
    Item {
        id: trailing
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        width: action.visible ? action.width : root.selectable ? Theme.iconSizeMedium : 0
        height: Theme.buttonHeightXS
        DIcon {
            anchors.centerIn: parent
            visible: root.selectable && !action.visible
            name: root.mode === "many" ? root.chosen ? "check_box" : "check_box_outline_blank" : root.chosen ? "radio_button_checked" : "radio_button_unchecked"
            filled: root.chosen
            size: Theme.iconSizeMedium
            color: Theme.withAlpha(Theme.surfaceText, root.chosen ? 1 : Ink.secondary)
        }
        DButton { id: action; visible: root.actionText !== ""; variant: "text"; buttonHeight: Theme.buttonHeightXS; text: root.actionText; onClicked: root.actionRequested() }
    }
}
