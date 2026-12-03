// Edits the saved name and optional type using the native DMS form controls.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels

Column {
    id: root
    required property string name
    required property string actionLabel
    property bool busy: false
    property bool canSubmit: true
    property string deviceKind: ""
    property string selectedKind: deviceKind
    signal accepted(string name, string kind)
    signal cancelled()
    spacing: Theme.spacingM
    readonly property bool valid: !busy && canSubmit && field.text.trim() !== ""
    function focusName() { field.forceActiveFocus(); }

    DTextField {
        id: field
        objectName: "digitalActivityDeviceName"
        width: parent.width
        text: root.name
        labelText: I18n.trFor("wellbeingInsights", "Device name")
        maximumLength: 120
        enabled: !root.busy
        onAccepted: if (root.valid) root.accepted(text.trim(), root.selectedKind)
    }
    DDropdown {
        objectName: "digitalActivityDeviceType"
        width: parent.width
        visible: root.deviceKind !== "" && root.deviceKind !== "screen"
        enabled: visible && !root.busy
        text: I18n.trFor("wellbeingInsights", "Device type")
        focusPolicy: Qt.StrongFocus
        options: optionValues.map(kind => I18n.trFor("wellbeingInsights", Labels.kind(kind)))
        optionValues: ["keyboard", "mouse", "touchpad"]
        currentValue: root.selectedKind
        onValueChanged: value => root.selectedKind = value
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingS
        DButton {
            objectName: "digitalActivityDeviceConfirm"
            text: root.actionLabel
            maximumWidth: parent.width
            wrapText: true
            variant: "filled"
            buttonHeight: Theme.buttonHeightXS
            enabled: root.valid
            onClicked: root.accepted(field.text.trim(), root.selectedKind)
        }
        DButton {
            text: I18n.trFor("wellbeingInsights", "Cancel")
            maximumWidth: parent.width
            variant: "text"
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy
            onClicked: root.cancelled()
        }
    }
}
