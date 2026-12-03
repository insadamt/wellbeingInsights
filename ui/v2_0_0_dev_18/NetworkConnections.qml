// Lists independent SSIDs and groups. The existing history destination owns network statistics.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format

Column {
    id: root
    property var report: null
    property string groupId: ""
    property bool editing: false
    property bool busy: false
    property string actionError: ""
    readonly property var currentGroup: report?.groups?.find(group => group.id === groupId) ?? null
    signal historyRequested(string type, string identifier)
    signal saveRequested(var draft)
    signal removeRequested(string groupId)
    spacing: Theme.spacingS

    function handleEscape() {
        if (busy) return true;
        if (editing) { editing = false; return true; }
        if (groupId) { groupId = ""; return true; }
        return false;
    }
    function beginEdit() {
        editing = true;
        editor.item?.focusName();
    }

    Loader {
        id: editor
        width: parent.width
        active: root.editing
        onLoaded: item.focusName()
        sourceComponent: NetworkGroupEditor {
            group: root.currentGroup
            networks: root.report?.networks ?? []
            icons: root.report?.icons ?? []
            busy: root.busy
            error: root.actionError
            onAccepted: draft => root.saveRequested(draft)
            onCancelled: root.editing = false
            onRemoveRequested: identifier => root.removeRequested(identifier)
        }
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingS
        visible: !root.editing
        ActivityBackButton {
            visible: root.groupId !== ""
            destinationLabel: I18n.trFor("wellbeingInsights", "Back to Connections")
            onClicked: root.groupId = ""
        }
        DButton {
            visible: root.currentGroup !== null
            text: I18n.trFor("wellbeingInsights", "Edit group")
            iconName: "edit"
            variant: "tonal"
            buttonHeight: Theme.buttonHeightXS
            onClicked: root.beginEdit()
        }
        DButton {
            visible: root.currentGroup !== null
            text: I18n.trFor("wellbeingInsights", "View history")
            iconName: "history"
            variant: "text"
            buttonHeight: Theme.buttonHeightXS
            onClicked: root.historyRequested("group", root.groupId)
        }
        DButton {
            objectName: "digitalActivityNetworkNewGroup"
            visible: root.groupId === ""
            enabled: (root.report?.networks?.filter(network => !network.group_id).length ?? 0) >= 2
            text: I18n.trFor("wellbeingInsights", "New group")
            iconName: "add"
            variant: "tonal"
            buttonHeight: Theme.buttonHeightXS
            onClicked: root.beginEdit()
        }
    }
    Column {
        visible: !root.editing
        width: parent.width
        spacing: Theme.spacingXS
        Repeater {
            model: root.currentGroup ? [root.currentGroup] : root.report?.groups ?? []
            NetworkRow {
                required property var modelData
                width: parent.width
                label: modelData.name
                iconName: modelData.icon
                subtitle: I18n.trFor("wellbeingInsights", "%1 networks").arg(modelData.members.length)
                value: Format.pair(modelData.rx, modelData.tx)
                actionable: !root.currentGroup
                onClicked: root.groupId = modelData.id
            }
        }
        Repeater {
            model: root.currentGroup?.members ?? root.report?.networks?.filter(network => !network.group_id) ?? []
            NetworkRow {
                required property var modelData
                width: parent.width
                label: modelData.name
                iconName: "wifi"
                subtitle: modelData.connected ? I18n.trFor("wellbeingInsights", "Connected") : ""
                value: Format.pair(modelData.rx, modelData.tx)
                actionable: true
                onClicked: root.historyRequested("network", modelData.id)
            }
        }
        StyledText {
            visible: !(root.report?.networks?.length)
            text: I18n.trFor("wellbeingInsights", "No Wi-Fi connections observed")
            color: Theme.surfaceVariantText
        }
    }
}
