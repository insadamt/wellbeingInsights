// One-line state of a page: why something is missing and the action that fixes it.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Tone.js" as Tone

Rectangle {
    id: root
    property string text: ""
    property string iconName: fault ? "warning" : "info"
    property bool fault: false
    property string actionText: ""
    property bool busy: false
    signal activated()
    visible: text !== ""
    implicitHeight: visible ? Math.max(label.implicitHeight + Theme.spacingS * 2, Theme.buttonHeightS) : 0
    radius: Theme.cornerRadius * 0.6
    color: Theme.withAlpha(fault ? Theme.warning : Theme.surfaceText, fault ? 0.1 : Ink.fill)
    Accessible.role: Accessible.AlertMessage
    Accessible.name: text

    DIcon {
        id: glyph
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        name: root.iconName
        size: Theme.iconSizeSmall + 2
        color: root.fault ? Tone.caution(Theme) : Theme.withAlpha(Theme.surfaceText, Ink.secondary)
    }
    StyledText {
        horizontalAlignment: Text.AlignLeft
        id: label
        anchors.left: glyph.right
        anchors.leftMargin: Theme.spacingS
        anchors.right: action.visible ? action.left : parent.right
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        font.pixelSize: Theme.fontSizeSmall + 1
    }
    DButton {
        id: action
        visible: root.actionText !== ""
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingXS
        anchors.verticalCenter: parent.verticalCenter
        buttonHeight: Theme.buttonHeightXS
        variant: "text"
        text: root.actionText
        busy: root.busy
        enabled: !root.busy
        onClicked: root.activated()
    }
}
