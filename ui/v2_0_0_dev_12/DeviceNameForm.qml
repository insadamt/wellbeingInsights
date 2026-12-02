// Provides the shared native name confirmation used by add, edit, merge, and separate.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    required property string name
    required property string actionLabel
    property bool busy: false
    property bool canSubmit: true
    signal accepted(string name)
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
        onAccepted: if (root.valid) root.accepted(text.trim())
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
            onClicked: root.accepted(field.text.trim())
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
