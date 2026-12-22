// What a page shows instead of content: one line saying why, and the action that changes it.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

Column {
    id: root
    property string iconName: "query_stats"
    property string text: ""
    property string actionText: ""
    property string actionName: ""
    property bool fault: false
    signal activated()
    spacing: Theme.spacingM
    topPadding: Theme.spacingXL
    bottomPadding: Theme.spacingXL
    DIcon {
        anchors.horizontalCenter: parent.horizontalCenter
        name: root.iconName
        size: Theme.iconSizeLarge
        color: root.fault ? Theme.warning : Theme.withAlpha(Theme.surfaceText, Ink.tertiary)
    }
    StyledText {
        width: Math.min(parent.width, Theme.fontSizeMedium * 30)
        anchors.horizontalCenter: parent.horizontalCenter
        horizontalAlignment: Text.AlignHCenter
        text: root.text
        color: Theme.withAlpha(Theme.surfaceText, Ink.secondary)
    }
    DButton {
        objectName: root.actionName
        visible: root.actionText !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        buttonHeight: Theme.buttonHeightXS
        variant: "tonal"
        text: root.actionText
        onClicked: root.activated()
    }
}
