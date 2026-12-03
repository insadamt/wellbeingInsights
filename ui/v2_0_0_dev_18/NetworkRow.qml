// Uses the native DMS list item for Network links, with the same compact geometry for report rows.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root
    property string label: ""
    property string subtitle: ""
    property string value: ""
    property string detail: ""
    property string iconName: "wifi"
    property bool wrapSubtitle: false
    property bool actionable: false
    property bool checkable: false
    property bool selected: false
    signal clicked()
    implicitHeight: Math.max(icon.implicitHeight, labels.implicitHeight, amounts.implicitHeight) + Theme.spacingS * 2
    height: implicitHeight
    Accessible.ignored: actionable
    Accessible.role: Accessible.StaticText
    Accessible.name: [label, subtitle, value, detail].filter(Boolean).join(", ")

    Rectangle {
        anchors.fill: parent
        visible: !root.actionable
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    }
    DListItem {
        id: action
        anchors.fill: parent
        visible: root.actionable
        isSelected: root.selected
        tooltipText: title.truncated ? root.label : ""
        Accessible.role: root.checkable ? Accessible.CheckBox : Accessible.Button
        Accessible.name: [root.label, root.subtitle, root.value].filter(Boolean).join(", ")
        Accessible.checkable: root.checkable
        Accessible.checked: root.selected
        onClicked: root.clicked()
    }
    DIcon {
        id: icon
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        name: root.checkable ? (root.selected ? "check_box" : "check_box_outline_blank") : root.iconName
        color: root.actionable ? action.contentColor : Theme.surfaceText
        size: Theme.iconSizeMedium
    }
    Column {
        id: labels
        anchors.left: icon.right
        anchors.leftMargin: Theme.spacingS
        anchors.right: amounts.left
        anchors.rightMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingXS
        StyledText {
            id: title
            width: parent.width
            text: root.label
            textFormat: Text.PlainText
            color: root.actionable ? action.contentColor : Theme.surfaceText
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            visible: root.subtitle !== ""
            text: root.subtitle
            textFormat: Text.PlainText
            color: root.actionable ? action.supportingContentColor : Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: root.wrapSubtitle ? Text.WordWrap : Text.NoWrap
            elide: Text.ElideRight
        }
    }
    Column {
        id: amounts
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, parent.width * 0.5)
        spacing: Theme.spacingXS
        StyledText {
            width: parent.width
            visible: root.value !== ""
            text: root.value
            color: root.actionable ? action.contentColor : Theme.surfaceText
            horizontalAlignment: Text.AlignRight
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            visible: root.detail !== ""
            text: root.detail
            color: root.actionable ? action.supportingContentColor : Theme.surfaceVariantText
            horizontalAlignment: Text.AlignRight
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
        }
    }
}
