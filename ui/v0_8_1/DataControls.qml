// Grouped archive settings with local action feedback; depends on the serialized daemon, lazy DMS picker and confirmation modal.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modals.Common
import "Presentation.js" as Dates

Column {
    id: root
    objectName: "wellbeingArchiveControls"
    property string pluginId: "wellbeingInsights"
    property var controller: null
    property var selectionReport: null
    property var initialSelection: selectionReport ? ({kind: selectionReport.period, anchor: selectionReport.current.start, start: selectionReport.current.start, end: selectionReport.current.end}) : ({kind: "day", anchor: Dates.dateKey(new Date())})
    property string exportQueryKey: "settingsExport"
    property bool live: visible && (Window.window?.visible ?? false)
    property bool advanced: false
    property string actionToken: ""
    property string pendingOperation: ""
    property string feedbackOperation: ""
    property string feedback: ""
    property bool feedbackError: false
    property var returnFocus: null
    readonly property bool actionPending: pendingOperation !== ""
    spacing: Theme.spacingM
    onLiveChanged: if (!live) picker.cancel()
    function resetForOpening() { picker.cancel(); feedback = ""; pendingOperation = ""; exportPeriod.reset(initialSelection); }
    function handleEscape() { if (picker.opened) { picker.cancel(); return true; } return exportPeriod.handleEscape(); }
    function pick(operation, button) {
        returnFocus = button;
        const date = controller?.currentDate || Dates.dateKey(new Date());
        const title = operation === "backup" ? "Save archive backup" : operation === "restore" ? "Choose backup to restore" : "Export usage as CSV";
        picker.show(operation, I18n.trFor(pluginId, title), operation === "backup" ? "wellbeing-" + date + ".json" : operation === "export" ? "wellbeing-" + date + ".csv" : "");
    }
    function execute(operation, path) {
        if (actionPending || !controller) return;
        if (operation !== "clear" && !path.startsWith("/")) {
            feedbackOperation = operation; feedbackError = true;
            feedback = I18n.trFor(pluginId, "Choose an absolute file path."); return;
        }
        if (operation === "restore") {
            confirmAction.showWithOptions({title: I18n.trFor(pluginId, "Replace archived history?"), message: I18n.trFor(pluginId, "Replaces plugin history, app identities and icons. A complete recovery backup is saved first. DMS history stays unchanged.\n\nBackup: %1").arg(path), confirmText: I18n.trFor(pluginId, "Restore"), danger: true, onConfirm: () => root.run(operation, path)});
        } else run(operation, path);
    }
    function run(operation, path) {
        if (!controller || actionPending) return;
        pendingOperation = operation; feedbackOperation = operation; feedback = ""; feedbackError = false;
        actionToken = controller.runAction(operation, path, operation === "restore" || operation === "clear", operation === "export" ? {start: exportPeriod.report.current.start, end: exportPeriod.report.current.end} : {});
    }
    function messageFor(operation) {
        return pendingOperation === operation ? I18n.trFor(pluginId, "Working…") : feedbackOperation === operation ? feedback : "";
    }
    Connections {
        target: root.controller
        function onActionCompleted(operation, result, requestToken) {
            if (root.pendingOperation !== operation || root.actionToken !== requestToken) return;
            root.pendingOperation = ""; root.feedbackError = false;
            root.feedback = operation === "clear" ? I18n.trFor(root.pluginId, "Plugin archive cleared.") : operation === "restore" ? I18n.trFor(root.pluginId, "Restored. Recovery backup: %1").arg(result.recovery_backup || "") : I18n.trFor(root.pluginId, "Saved: %1").arg(result.path || "");
        }
        function onActionFailed(operation, message, requestToken) {
            if (root.pendingOperation !== operation || root.actionToken !== requestToken) return;
            root.pendingOperation = ""; root.feedbackError = true; root.feedback = message;
        }
    }
    ConfirmModal { id: confirmAction }
    ArchiveFilePicker {
        id: picker
        onChosen: (operation, path) => root.execute(operation, path)
        onDismissed: if (root.live) root.returnFocus?.forceActiveFocus()
    }
    ArchiveSection {
        width: parent.width
        title: I18n.trFor(root.pluginId, "Archive status")
        description: I18n.trFor(root.pluginId, "History stays on this device. Background archiving continues with this window closed.")
        Row {
            spacing: Theme.spacingS
            DIcon { name: root.controller?.sourceConnected ? "cloud_done" : "cloud_off"; size: Theme.iconSizeMedium; color: Theme.primary }
            StyledText { width: Math.max(0, parent.parent.width - Theme.iconSizeMedium - Theme.spacingS); text: root.controller?.sourceConnected ? I18n.trFor(root.pluginId, "DMS tracking connected") : I18n.trFor(root.pluginId, "Showing saved history; tracking unavailable"); wrapMode: Text.WordWrap }
        }
        StyledText { width: parent.width; text: I18n.trFor(root.pluginId, "Last successful sync: %1").arg(Dates.syncLabel(root.controller?.lastSync, Qt.locale())); color: Theme.surfaceVariantText; wrapMode: Text.WordWrap }
        StyledText { width: parent.width; text: root.controller?.archiveLocation ?? ""; color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.WrapAnywhere }
    }
    ArchiveSection {
        width: parent.width
        title: I18n.trFor(root.pluginId, "Backup")
        description: I18n.trFor(root.pluginId, "Save all history, identities, combinations and preserved icons as JSON.")
        DButton { id: backupButton; text: I18n.trFor(root.pluginId, "Save backup…"); iconName: "save"; enabled: !!root.controller && !root.actionPending; onClicked: root.pick("backup", backupButton) }
        StyledText { width: parent.width; visible: text !== ""; text: root.messageFor("backup"); color: root.feedbackError ? Theme.error : Theme.surfaceVariantText; wrapMode: Text.WrapAnywhere }
    }
    ArchiveSection {
        width: parent.width
        title: I18n.trFor(root.pluginId, "CSV export")
        description: I18n.trFor(root.pluginId, "Choose a period here. This selection does not change Insights.")
        ExportPeriod { id: exportPeriod; width: parent.width; controller: root.controller; queryKey: root.exportQueryKey; initialSelection: root.initialSelection; live: root.live }
        DButton { id: exportButton; text: I18n.trFor(root.pluginId, "Export CSV…"); iconName: "download"; enabled: !!root.controller && !root.actionPending && exportPeriod.ready; onClicked: root.pick("export", exportButton) }
        StyledText { width: parent.width; visible: text !== ""; text: root.messageFor("export"); color: root.feedbackError ? Theme.error : Theme.surfaceVariantText; wrapMode: Text.WrapAnywhere }
    }
    ArchiveSection {
        width: parent.width
        title: I18n.trFor(root.pluginId, "Restore")
        description: I18n.trFor(root.pluginId, "Replace the plugin archive from a JSON backup. A recovery copy is created before replacement.")
        DButton { id: restoreButton; text: I18n.trFor(root.pluginId, "Choose backup…"); iconName: "restore"; variant: "tonal"; enabled: !!root.controller && !root.actionPending; onClicked: root.pick("restore", restoreButton) }
        StyledText { width: parent.width; visible: text !== ""; text: root.messageFor("restore"); color: root.feedbackError ? Theme.error : Theme.surfaceVariantText; wrapMode: Text.WrapAnywhere }
    }
    DButton { text: root.advanced ? I18n.trFor(root.pluginId, "Hide typed paths") : I18n.trFor(root.pluginId, "Type a file path…"); variant: "text"; onClicked: root.advanced = !root.advanced }
    Column {
        width: parent.width; visible: root.advanced; spacing: Theme.spacingS
        DTextField { id: typedPath; width: parent.width; labelText: I18n.trFor(root.pluginId, "Absolute file path"); placeholderText: "/home/user/wellbeing.json" }
        Flow {
            width: parent.width; spacing: Theme.spacingS; enabled: !!root.controller && !root.actionPending
            DButton { text: I18n.trFor(root.pluginId, "Save backup"); enabled: typedPath.text.startsWith("/"); onClicked: root.execute("backup", typedPath.text) }
            DButton { text: I18n.trFor(root.pluginId, "Export CSV"); enabled: typedPath.text.startsWith("/") && exportPeriod.ready; onClicked: root.execute("export", typedPath.text) }
            DButton { text: I18n.trFor(root.pluginId, "Restore backup"); enabled: typedPath.text.startsWith("/"); onClicked: root.execute("restore", typedPath.text) }
        }
    }
    ArchiveSection {
        width: parent.width
        title: I18n.trFor(root.pluginId, "Delete archive")
        description: I18n.trFor(root.pluginId, "Deletes plugin usage, identities, combinations, snapshots and saved icons. DMS history and external backups remain. Today's counters may return on the next sync.")
        DButton {
            text: I18n.trFor(root.pluginId, "Delete plugin archive…"); iconName: "delete"; variant: "text"; danger: true; enabled: !!root.controller && !root.actionPending
            onClicked: confirmAction.showWithOptions({title: I18n.trFor(root.pluginId, "Delete the complete plugin archive?"), message: I18n.trFor(root.pluginId, "This removes the plugin's saved history and app catalog. External backups and DMS data remain unchanged."), confirmText: I18n.trFor(root.pluginId, "Delete archive"), danger: true, onConfirm: () => root.run("clear", "")})
        }
        StyledText { width: parent.width; visible: text !== ""; text: root.messageFor("clear"); color: root.feedbackError ? Theme.error : Theme.surfaceVariantText; wrapMode: Text.WrapAnywhere }
    }
}
