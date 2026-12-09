// One page heading for every section: title, optional subtitle, and right-aligned page actions.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root
    property string pluginId: "wellbeingInsights"
    property string title: ""
    property string subtitle: ""
    property string iconName: ""
    // Page-level actions (Add, New group…); filters belong in the period toolbar instead.
    property alias actions: actionRow.children
    implicitHeight: Math.max(heading.implicitHeight, actionRow.implicitHeight)
    Accessible.role: Accessible.Heading
    Accessible.name: title

    Row {
        id: heading
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - (actionRow.implicitWidth > 0 ? actionRow.implicitWidth + Theme.spacingM : 0))
        spacing: Theme.spacingS
        DIcon {
            visible: root.iconName !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: root.iconName
            size: Theme.iconSizeMedium
            color: Theme.surfaceText
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - (root.iconName ? Theme.iconSizeMedium + Theme.spacingS : 0))
            StyledText {
                objectName: "digitalActivityPageTitle"
                width: parent.width
                text: root.title
                font.pixelSize: Theme.fontSizeXLarge
                font.weight: Theme.fontWeightMedium
                color: Theme.surfaceText
                elide: Text.ElideRight
            }
            StyledText {
                visible: root.subtitle !== ""
                width: parent.width
                text: root.subtitle
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                elide: Text.ElideRight
            }
        }
    }
    Row {
        id: actionRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
    }
}
