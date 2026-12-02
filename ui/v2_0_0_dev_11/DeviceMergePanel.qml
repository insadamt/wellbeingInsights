// Collects the merged device name and type using the saved selection and native DMS controls.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as DeviceLabels

Rectangle {
    id: root
    required property int selectedCount
    required property var kinds
    required property string selectedKind
    required property string deviceName
    property bool busy: false
    property bool canMerge: false
    signal nameEdited(string name)
    signal kindEdited(string kind)
    signal accepted()
    signal cancelled()
    implicitHeight: mergeBar.implicitHeight + Theme.spacingM * 2
    radius: Math.min(8, Theme.cornerRadius)
    color: Theme.withAlpha(Theme.primary, 0.10)
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.primary, 0.35)
    Column {
        id: mergeBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Theme.spacingM
        spacing: Theme.spacingS
        StyledText {
            width: parent.width
            text: I18n.trFor("wellbeingInsights", "Select entries for the same device.")
            wrapMode: Text.Wrap
            font.weight: Theme.fontWeightMedium
        }
        DTextField {
            width: parent.width
            visible: root.selectedCount > 1
            enabled: !root.busy
            labelText: I18n.trFor("wellbeingInsights", "Device name")
            maximumLength: 120
            text: root.deviceName
            onTextEdited: root.nameEdited(text)
        }
        DDropdown {
            width: parent.width
            visible: root.kinds.length > 1
            enabled: !root.busy
            Accessible.name: I18n.trFor("wellbeingInsights", "Device type")
            optionValues: root.kinds
            options: optionValues.map(kind => I18n.trFor("wellbeingInsights", DeviceLabels.kind(kind)))
            currentValue: root.selectedKind
            onValueChanged: value => root.kindEdited(value)
        }
        Flow {
            width: parent.width
            spacing: Theme.spacingS
            DButton {
                variant: "filled"
                text: I18n.trFor("wellbeingInsights", "Merge")
                enabled: root.canMerge
                onClicked: root.accepted()
            }
            DButton {
                variant: "text"
                text: I18n.trFor("wellbeingInsights", "Cancel")
                enabled: !root.busy
                onClicked: root.cancelled()
            }
        }
    }
}
