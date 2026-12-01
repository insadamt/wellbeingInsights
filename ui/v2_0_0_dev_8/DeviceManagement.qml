// Shares DMS device renaming and grouping controls. Keyboard mode also exposes history deletion.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modals.Common

Column {
    id: root
    required property var devices
    required property var connected
    property bool pointing: false
    readonly property string operationPrefix: pointing ? "pointing_" : "keyboard_"
    property string editing: ""
    property bool selecting: false
    property var members: []
    property string pending: ""
    property string error: ""
    signal submitted(var request)
    signal back()
    spacing: Theme.spacingS

    function reset() {
        editing = "";
        selecting = false;
        members = [];
        error = "";
    }
    function showRename(device) {
        reset();
        editing = device.id;
        label.text = device.name;
        label.forceActiveFocus();
    }
    function toggleMember(id) {
        members = members.includes(id) ? members.filter(member => member !== id) : [...members, id];
    }
    function handleEscape() {
        if (editing || selecting) reset();
        else if (!pointing) back();
        else return false;
        return true;
    }

    ConfirmModal { id: confirmDelete; objectName: "keyboardDeleteConfirmation" }

    function confirmDeviceDeletion(device, connected) {
        confirmDelete.showWithOptions({
            title: I18n.trFor("wellbeingInsights", "Delete %1?").arg(device.name),
            message: connected
                ? I18n.trFor("wellbeingInsights", "Deletes this keyboard’s press and repeat history. The connected keyboard will appear again with fresh counts.")
                : I18n.trFor("wellbeingInsights", "Deletes this keyboard’s press and repeat history."),
            confirmText: I18n.trFor("wellbeingInsights", "Delete"),
            danger: true,
            onConfirm: () => root.submitted({operation: "keyboard_delete", device: device.id})
        });
    }

    Row {
        visible: !root.pointing || (!root.selecting && !root.editing && root.devices.length > 0)
        width: parent.width
        spacing: Theme.spacingS
        DActionButton {
            visible: !root.pointing
            iconName: "arrow_back"
            tooltipText: I18n.trFor("wellbeingInsights", "Back to keyboard statistics")
            onClicked: root.handleEscape()
        }
        DButton {
            text: root.pointing ? I18n.trFor("wellbeingInsights", "Merge devices")
                : I18n.trFor("wellbeingInsights", "Merge keyboards")
            iconName: "merge"
            enabled: !root.pending && root.devices.filter(item => !item.members && !item.group).length >= 2
            visible: !root.selecting && !root.editing
            onClicked: {
                root.selecting = true;
                label.text = "";
            }
        }
    }
    DTextField {
        id: label
        visible: root.editing !== "" || root.selecting
        width: parent.width
        maximumLength: 120
        labelText: root.selecting ? I18n.trFor("wellbeingInsights", "Group name")
            : root.pointing ? I18n.trFor("wellbeingInsights", "Device name") : I18n.trFor("wellbeingInsights", "Keyboard name")
    }
    StyledText {
        visible: root.error !== ""
        text: root.error
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.error
    }
    Row {
        visible: label.visible
        spacing: Theme.spacingS
        DButton { text: I18n.trFor("wellbeingInsights", "Cancel"); enabled: !root.pending; variant: "text"; onClicked: root.reset() }
        DButton {
            text: root.selecting ? I18n.trFor("wellbeingInsights", "Merge") : I18n.trFor("wellbeingInsights", "Save")
            enabled: !root.pending && (root.selecting ? (root.members.length >= 2 && label.text.trim() !== "") : (label.text.trim() !== "" || !root.editing.startsWith("group:")))
            onClicked: root.selecting
                ? root.submitted({operation: root.operationPrefix + "merge", name: label.text, members: root.members})
                : root.submitted({operation: root.operationPrefix + "rename", name: label.text, device: root.editing})
        }
    }

    Repeater {
        model: root.devices
        DCard {
            id: card
            required property var modelData
            readonly property bool isGroup: !!modelData.members
            readonly property bool isConnected: isGroup
                ? modelData.members.some(id => root.connected?.includes(id))
                : !!root.connected?.includes(modelData.id)
            readonly property string connectionLabel: root.connected === null
                ? I18n.trFor("wellbeingInsights", "Status unavailable")
                : isConnected ? I18n.trFor("wellbeingInsights", "Connected")
                    : I18n.trFor("wellbeingInsights", "Disconnected")
            readonly property string typeLabel: isGroup ? I18n.trFor("wellbeingInsights", "Group")
                : modelData.kind === "touchpad" ? I18n.trFor("wellbeingInsights", "Touchpad")
                    : I18n.trFor("wellbeingInsights", "Mouse")
            visible: !root.selecting || (!isGroup && !modelData.group)
            width: parent.width
            implicitHeight: Math.max(actions.implicitHeight, deviceLabel.implicitHeight) + pad * 2

            Item {
                width: parent.width
                height: Math.max(actions.implicitHeight, deviceLabel.implicitHeight)
                Column {
                    id: deviceLabel
                    width: Math.max(0, parent.width - actions.width - Theme.spacingS)
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    StyledText {
                        width: parent.width
                        text: card.modelData.name
                        color: root.pointing || card.isConnected ? card.contentColor : card.mutedColor
                        elide: Text.ElideRight
                        Accessible.description: root.pointing ? "" : card.connectionLabel
                    }
                    StyledText {
                        visible: root.pointing
                        width: parent.width
                        text: I18n.trFor("wellbeingInsights", "%1 · %2").arg(card.typeLabel).arg(card.connectionLabel)
                        color: card.mutedColor
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }
                }
                Row {
                    id: actions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.spacingXS
                    DActionButton {
                        visible: root.selecting
                        iconName: root.members.includes(card.modelData.id) ? "check_box" : "check_box_outline_blank"
                        tooltipText: card.modelData.name
                        Accessible.role: Accessible.CheckBox
                        Accessible.checkable: true
                        Accessible.checked: root.members.includes(card.modelData.id)
                        onClicked: root.toggleMember(card.modelData.id)
                    }
                    DActionButton {
                        visible: !root.selecting
                        enabled: !root.pending
                        iconName: "edit"
                        tooltipText: I18n.trFor("wellbeingInsights", "Rename %1").arg(card.modelData.name)
                        onClicked: root.showRename(card.modelData)
                    }
                    DActionButton {
                        visible: !root.pointing && !root.selecting && !card.isGroup
                        enabled: !root.pending
                        objectName: "keyboardDeleteDevice"
                        iconName: "delete"
                        tooltipText: I18n.trFor("wellbeingInsights", "Delete %1").arg(card.modelData.name)
                        onClicked: root.confirmDeviceDeletion(card.modelData, card.isConnected)
                    }
                    DActionButton {
                        visible: !root.selecting && card.isGroup
                        enabled: !root.pending
                        iconName: "call_split"
                        tooltipText: I18n.trFor("wellbeingInsights", "Unmerge %1").arg(card.modelData.name)
                        onClicked: root.submitted({operation: root.operationPrefix + "unmerge", device: card.modelData.id})
                    }
                }
            }
        }
    }
}
