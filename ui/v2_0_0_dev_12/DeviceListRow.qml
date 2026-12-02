// Displays one saved device as a compact native DMS action row in browsing and merge selection.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels

DButton {
    id: root
    required property var device
    property bool selecting: false
    property bool checkedForMerge: false
    readonly property var transports: Labels.transports(device)
    readonly property string kindLabel: I18n.trFor("wellbeingInsights", Labels.kind(device.kind))
    readonly property string connectionLabel: transports.map(value => I18n.trFor("wellbeingInsights", Labels.transport(value))).join(", ")
    buttonHeight: Math.max(Theme.iconSizeMedium + Theme.spacingM * 2, content.implicitHeight + Theme.spacingS * 2)
    radius: Math.min(Theme.cornerRadius, 8)
    variant: checkedForMerge ? "tonal" : "text"
    backgroundColor: checkedForMerge ? Theme.secondaryContainer : Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, 0.28)
    Accessible.name: [device.name, kindLabel, connectionLabel].filter(Boolean).join(", ")
    Accessible.role: selecting ? Accessible.CheckBox : Accessible.Button
    Accessible.checkable: selecting
    Accessible.checked: checkedForMerge

    Row {
        id: content
        x: Theme.spacingM
        width: Math.max(0, root.width - 2 * x)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        DIcon {
            name: Labels.icon(root.device.kind)
            size: Theme.iconSizeMedium
            anchors.verticalCenter: parent.verticalCenter
        }
        Column {
            width: Math.max(0, content.width - icons.width - Theme.iconSizeMedium - Theme.iconSizeSmall - 3 * content.spacing)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXS
            StyledText {
                width: parent.width
                text: root.device.name
                textFormat: Text.PlainText
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            StyledText {
                width: parent.width
                text: root.kindLabel
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
                elide: Text.ElideRight
            }
        }
        Row {
            id: icons
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXS
            Repeater {
                model: root.transports
                DIcon {
                    required property string modelData
                    name: Labels.transportIcon(modelData)
                    size: Theme.iconSizeSmall
                    color: Theme.surfaceVariantText
                }
            }
        }
        DIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.selecting ? (root.checkedForMerge ? "check_box" : "check_box_outline_blank")
                : I18n.isRtl ? "chevron_left" : "chevron_right"
            size: Theme.iconSizeSmall
            color: Theme.surfaceVariantText
        }
    }
}
