// Edits membership without changing the underlying Wi-Fi identities or sessions.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property var group: null
    property var networks: []
    property var icons: []
    property bool busy: false
    property string error: ""
    property var members: group?.members.map(network => network.id) ?? []
    property string icon: group?.icon ?? "wifi"
    readonly property bool valid: !busy && nameField.text.trim() !== "" && members.length >= 2
    signal accepted(var draft)
    signal cancelled()
    signal removeRequested(string groupId)
    spacing: Theme.spacingS

    function focusName() { nameField.forceActiveFocus(); }
    function save() {
        if (valid) accepted({group_id: group?.id ?? "", name: nameField.text.trim(), icon: icon, members: members});
    }

    DTextField {
        id: nameField
        objectName: "digitalActivityNetworkGroupName"
        width: parent.width
        labelText: I18n.trFor("wellbeingInsights", "Group name")
        text: root.group?.name ?? ""
        maximumLength: 80
        enabled: !root.busy
        onAccepted: root.save()
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingXS
        Repeater {
            model: root.icons
            DActionButton {
                required property string modelData
                readonly property var names: ({
                    wifi: "Wi-Fi", home: "Home", work: "Work", school: "School", public: "Public",
                    travel_explore: "Travel", folder: "Folder"
                })
                iconName: modelData
                tooltipText: I18n.trFor("wellbeingInsights", names[modelData])
                backgroundColor: root.icon === modelData ? Theme.secondaryContainer : "transparent"
                Accessible.name: tooltipText
                Accessible.selected: root.icon === modelData
                enabled: !root.busy
                onClicked: root.icon = modelData
            }
        }
    }
    Repeater {
        model: root.networks.filter(network => !network.group_id || network.group_id === root.group?.id)
        NetworkRow {
            objectName: "digitalActivityNetworkGroupMember"
            required property var modelData
            width: parent.width
            label: modelData.name
            actionable: !root.busy
            checkable: true
            selected: root.members.includes(modelData.id)
            onClicked: root.members = selected ? root.members.filter(id => id !== modelData.id)
                : root.members.concat(modelData.id)
        }
    }
    StyledText {
        width: parent.width
        visible: root.error !== ""
        text: root.error
        textFormat: Text.PlainText
        color: Theme.error
        wrapMode: Text.WordWrap
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingS
        DButton {
            objectName: "digitalActivityNetworkGroupSave"
            text: I18n.trFor("wellbeingInsights", "Save group")
            variant: "filled"
            buttonHeight: Theme.buttonHeightXS
            enabled: root.valid
            onClicked: root.save()
        }
        DButton {
            text: I18n.trFor("wellbeingInsights", "Cancel")
            variant: "text"
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy
            onClicked: root.cancelled()
        }
        DButton {
            visible: root.group !== null
            text: I18n.trFor("wellbeingInsights", "Ungroup")
            variant: "text"
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy
            onClicked: root.removeRequested(root.group.id)
        }
    }
}
