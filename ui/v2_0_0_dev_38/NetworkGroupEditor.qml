// Sheet that counts several Wi-Fi networks as one place, such as the 2.4 and 5 GHz names of the same router.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Tone.js" as Tone

Sheet {
    id: root
    objectName: "digitalActivityNetworkGroupSheet"
    property var controller: null
    property var group: null
    property var networks: []
    property var icons: []
    property var members: []
    property string icon: "wifi"
    property string pending: ""
    property bool removing: false
    readonly property var names: ({wifi: "Wi-Fi", home: "Home", work: "Work", school: "School", public: "Public", travel_explore: "Travel", folder: "Other"})
    readonly property var available: networks.filter(network => !network.group_id || network.group_id === group?.id)
    signal finished()
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function edit(next) {
        group = next;
        nameField.text = next?.name ?? "";
        icon = next?.icon ?? "wifi";
        members = (next?.members ?? []).map(member => member.id);
        pending = "";
        error = "";
        open();
    }
    title: group ? tr("Edit group") : tr("Group networks")
    primaryName: "digitalActivityNetworkGroupSave"
    primaryEnabled: nameField.text.trim() !== "" && members.length > 1
    hint: nameField.text.trim() === "" ? tr("Enter a name") : tr("Choose at least two networks")
    busy: pending !== ""
    firstField: nameField
    onAccepted: { error = ""; pending = controller.runAction("network_group_save", "", false, {group_id: group?.id ?? "", name: nameField.text.trim(), icon: icon, members: members}); }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onActionCompleted(operation, result, key) { if (key === root.pending) { root.pending = ""; root.close(); root.finished(); } }
        function onActionFailed(operation, message, key) { if (key === root.pending) { root.pending = ""; root.error = message; } }
    }

    Field { id: nameField; objectName: "digitalActivityNetworkGroupName"; labelText: root.tr("Name"); maximumLength: 80; onAccepted: root.submit() }
    Flow {
        width: parent.width
        spacing: Theme.spacingXS
        Repeater {
            model: root.icons
            DActionButton {
                required property string modelData
                buttonSize: Theme.buttonHeightS
                iconName: modelData
                iconFilled: root.icon === modelData
                iconColor: root.icon === modelData ? Theme.onPrimary : Theme.surfaceText
                backgroundColor: root.icon === modelData ? Theme.primary : "transparent"
                tooltipText: root.tr(root.names[modelData] ?? "Other")
                Accessible.name: tooltipText
                Accessible.selected: root.icon === modelData
                onClicked: root.icon = modelData
            }
        }
    }
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Networks"); count: root.members.length ? String(root.members.length) : "" }
        Repeater {
            model: root.available
            ChoiceRow {
                required property var modelData
                objectName: "digitalActivityNetworkGroupMember"
                mode: "many"
                iconName: "wifi"
                text: modelData.name
                chosen: root.members.includes(modelData.id)
                onClicked: root.members = chosen ? root.members.filter(id => id !== modelData.id) : root.members.concat(modelData.id)
            }
        }
    }
    DButton {
        objectName: "digitalActivityNetworkUngroup"
        visible: root.group !== null
        variant: "text"
        textColor: Tone.increase(Theme)
        iconName: "link_off"
        text: root.tr("Ungroup")
        enabled: !root.busy
        onClicked: { root.error = ""; root.pending = root.controller.runAction("network_group_remove", "", false, {group_id: root.group.id}); }
    }
}
