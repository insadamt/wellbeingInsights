// Counts several apps as one: what is combined, the name and icon they share, and what the result adds up to.
// The helper previews the exact result and rejects the change if the apps changed meanwhile.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "Sources.js" as Sources

Sheet {
    id: root
    objectName: "wellbeingCombineSheet"
    property var controller: null
    property var selection: ({kind: "day"})
    property var ids: []
    property string iconId: ""
    property string pending: ""
    property string reviewed: ""
    readonly property var apps: preview.report?.apps ?? []
    // Apps whose icon looks the same offer no choice.
    readonly property var icons: apps.filter((app, index) => app.icon_hash && apps.findIndex(other => other.icon_hash === app.icon_hash) === index)
    signal combined()
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function review(list) {
        ids = list;
        pending = "";
        error = "";
        reviewed = "";
        preview.clear();
        open();
    }
    title: tr("Combine apps")
    primaryText: tr("Combine")
    primaryName: "wellbeingConfirmMerge"
    primaryEnabled: preview.report !== null && nameField.text.trim() !== ""
    hint: preview.report === null ? tr("Checking…") : tr("Enter a name")
    busy: pending !== ""
    firstField: nameField
    onAccepted: {
        const chosen = icons.find(app => app.canonical_id === iconId);
        const ordered = chosen ? [chosen.canonical_id].concat(ids.filter(id => id !== chosen.canonical_id && !chosen.source_ids.includes(id))) : ids;
        error = "";
        pending = controller.runAction("merge", "", true, {app_ids: ordered, membership_signature: preview.report.membership_signature, name: nameField.text.trim(), icon_hash: chosen?.icon_hash ?? ""});
    }
    ReportQuery {
        id: preview
        controller: root.controller
        live: root.opened && root.pending === ""
        key: "managerPreview"
        request: root.ids.length > 1 ? Object.assign({}, root.selection, {operation: "merge_preview", metric: "screen_time", app_ids: root.ids}) : null
        onReportChanged: {
            // A refreshed preview must not overwrite the name or icon being edited.
            if (!report || root.reviewed === report.membership_signature) return;
            root.reviewed = report.membership_signature;
            nameField.text = report.apps[0].name;
            root.iconId = root.icons[0]?.canonical_id ?? "";
        }
        onErrorChanged: root.error = error
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onActionCompleted(operation, result, key) { if (key === root.pending) { root.pending = ""; root.close(); root.combined(); } }
        function onActionFailed(operation, message, key) { if (key === root.pending) { root.pending = ""; root.error = message; } }
    }

    Field { id: nameField; objectName: "wellbeingMergeName"; labelText: root.tr("Shown as"); maximumLength: 512; onAccepted: root.submit() }
    Column {
        width: parent.width
        visible: root.icons.length > 1
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Icon") }
        IconChoice { width: parent.width; choices: root.icons.map(app => ({id: app.canonical_id, app: app})); value: root.iconId; onChosen: id => root.iconId = id }
    }
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        SectionTitle { width: parent.width; title: root.tr("Apps"); count: root.apps.length ? String(root.apps.length) : "" }
        Repeater {
            model: root.apps
            ChoiceRow {
                required property var modelData
                mode: ""
                app: modelData
                text: modelData.name
                detail: modelData.sources.length > 1 ? root.tr("Combined from %1").arg(modelData.sources.length) : Sources.describe(modelData.sources[0], value => root.tr(value))
            }
        }
    }
    FigureTable {
        width: parent.width
        fair: false
        widest: 1
        visible: preview.report !== null
        figures: [
            {label: root.tr("Together, shown period"), value: Dates.compactDuration(preview.report?.selected.current.total ?? 0)},
            {label: root.tr("Together, all time"), value: Dates.compactDuration(preview.report?.all_time.current.total ?? 0)}
        ]
    }
}
