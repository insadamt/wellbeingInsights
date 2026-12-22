// Edits a combined app: its name and icon, and which of its sources are taken out again.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Sources.js" as Sources

Sheet {
    id: root
    objectName: "wellbeingGroupEditor"
    property var controller: null
    // {app, members, membership_signature}
    property var group: null
    property string iconHash: ""
    property string iconPath: ""
    property string pending: ""
    property var leaving: null
    readonly property var icons: (group?.members ?? []).filter((member, index, all) => member.icon_hash && all.findIndex(other => other.icon_hash === member.icon_hash) === index)
    readonly property bool changed: group !== null && (nameField.text.trim() !== group.app.name || iconPath !== "" || iconHash !== group.app.icon_hash)
    signal finished()
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function origin(id) { return Sources.describe(group?.app.sources.find(source => source.raw_id === id) ?? {raw_id: id}, text => tr(text)); }
    function edit(next) {
        group = next;
        nameField.text = next.app.name;
        iconHash = next.app.icon_hash;
        iconPath = "";
        leaving = null;
        pending = "";
        error = "";
        open();
    }
    title: leaving ? tr("Separate app") : group?.app.name ?? ""
    nested: leaving !== null
    onReturned: { leaving = null; error = ""; }
    primaryName: "wellbeingSaveGroup"
    primaryText: leaving ? tr("Separate") : tr("Save")
    primaryEnabled: leaving !== null || changed && nameField.text.trim() !== ""
    hint: nameField.text.trim() === "" ? tr("Enter a name") : ""
    busy: pending !== ""
    firstField: nameField
    onAccepted: {
        const reviewed = {group_id: group.app.canonical_id, membership_signature: group.membership_signature};
        error = "";
        pending = leaving ? controller.runAction("remove_group_member", "", true, Object.assign({}, reviewed, {source_id: leaving.id}))
            : controller.runAction("update_group", "", false, Object.assign({}, reviewed, {name: nameField.text.trim(), icon_hash: iconHash, icon_path: iconPath}));
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onActionCompleted(operation, result, key) { if (key === root.pending) { root.pending = ""; root.close(); root.finished(); } }
        function onActionFailed(operation, message, key) { if (key === root.pending) { root.pending = ""; root.error = message; } }
    }
    ArchiveFilePicker { id: picker; onChosen: (operation, path) => { root.iconPath = path; } }

    Field { id: nameField; objectName: "wellbeingGroupName"; visible: root.leaving === null; labelText: root.tr("Shown as"); maximumLength: 512; onAccepted: root.submit() }
    Column {
        width: parent.width
        visible: root.leaving === null
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Icon") }
        IconChoice {
            width: parent.width
            offersFile: true
            choices: root.icons.map(member => ({id: member.icon_hash, app: member})).concat(root.iconPath ? [{id: "file", app: {name: root.tr("Chosen image"), icon: "file://" + root.iconPath, source_ids: []}}] : [])
            value: root.iconPath ? "file" : root.iconHash
            onChosen: id => { if (id !== "file") { root.iconHash = id; root.iconPath = ""; } }
            onFileRequested: picker.show("icon", root.tr("Choose an icon"), "")
        }
    }
    Column {
        width: parent.width
        visible: root.leaving === null
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Combined from"); count: String(root.group?.members.length ?? "") }
        Repeater {
            model: root.group?.members ?? []
            ChoiceRow {
                required property var modelData
                mode: ""
                app: modelData
                text: modelData.name
                detail: root.origin(modelData.id)
                actionText: root.tr("Separate")
                onActionRequested: { root.error = ""; root.leaving = modelData; }
            }
        }
    }
    StyledText {
        horizontalAlignment: Text.AlignLeft
        width: parent.width
        visible: root.leaving !== null
        text: root.tr("“%1” (%2) will count as its own app again, with its past use.").arg(root.leaving?.name ?? "").arg(root.leaving ? root.origin(root.leaving.id) : "")
        textFormat: Text.PlainText
    }
}
