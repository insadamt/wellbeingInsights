// Archive settings for backups, export, and advanced storage. Uses the shared daemon and file dialogs.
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
    property var pickedExportRange: null
    readonly property bool actionPending: pendingOperation !== ""
    spacing: Theme.spacingM
    onLiveChanged: if (!live) picker.cancel()
    function resetForOpening() { picker.cancel(); advanced = false; feedback = ""; pendingOperation = ""; exportPeriod.reset(initialSelection); }
    function handleEscape() { if (picker.opened) { picker.cancel(); return true; } return exportPeriod.handleEscape(); }
    function pick(operation, button) {
        returnFocus = button;
        pickedExportRange = operation === "export" ? exportPeriod.range : null;
        const date = controller?.currentDate || Dates.dateKey(new Date());
        const title = operation === "backup" ? "Save archive backup" : operation === "restore" ? "Choose backup to restore" : "Export usage as CSV";
        picker.show(operation, I18n.trFor(pluginId, title), operation === "backup" ? "wellbeing-" + date + ".json" : operation === "export" ? "wellbeing-" + date + ".csv" : "");
    }
    function execute(operation, path, exportRange = exportPeriod.range) {
        if (actionPending || !controller) return;
        if (operation === "export" && !exportRange) return;
        if (operation !== "clear" && !path.startsWith("/")) {
            feedbackOperation = operation; feedbackError = true;
            feedback = I18n.trFor(pluginId, "Choose an absolute file path."); return;
        }
        if (operation === "restore") {
            confirmAction.showWithOptions({title: I18n.trFor(pluginId, "Replace archived history?"), message: I18n.trFor(pluginId, "Replaces plugin history, app identities and icons. A complete recovery backup is saved first. DMS history stays unchanged.\n\nBackup: %1").arg(path), confirmText: I18n.trFor(pluginId, "Restore"), danger: true, onConfirm: () => root.run(operation, path)});
        } else run(operation, path, exportRange);
    }
    function run(operation, path, exportRange = null) {
        if (!controller || actionPending) return;
        pendingOperation = operation; feedbackOperation = operation; feedback = ""; feedbackError = false;
        actionToken = controller.runAction(operation, path, operation === "restore" || operation === "clear", operation === "export" ? exportRange : {});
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
        onChosen: (operation, path) => root.execute(operation, path, root.pickedExportRange)
        onDismissed: { root.pickedExportRange = null; if (root.live) root.returnFocus?.forceActiveFocus(); }
    }
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        StyledText {
            width: parent.width
            text: I18n.trFor(root.pluginId, "Archive")
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.Wrap
        }
        StyledText {
            width: parent.width
            text: !root.controller?.sourceConnected ? I18n.trFor(root.pluginId, "Showing saved history")
                : root.controller.lastSync ? I18n.trFor(root.pluginId, "Last synced %1").arg(Dates.syncLabel(root.controller.lastSync, Qt.locale()))
                : I18n.trFor(root.pluginId, "Tracking connected")
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
    }
    ArchiveSection {
        compact: true
        width: parent.width
        title: I18n.trFor(root.pluginId, "Backups")
        description: I18n.trFor(root.pluginId, "Back up usage, app groups, and devices.")
        Flow {
            width: parent.width
            spacing: Theme.spacingS
            DButton { id: backupButton; maximumWidth: parent.width; buttonHeight: Theme.buttonHeightXS; variant: "filled"; text: I18n.trFor(root.pluginId, "Save backup"); iconName: "save"; enabled: !!root.controller && !root.actionPending; onClicked: root.pick("backup", backupButton) }
            DButton { id: restoreButton; maximumWidth: parent.width; buttonHeight: Theme.buttonHeightXS; text: I18n.trFor(root.pluginId, "Restore backup"); iconName: "restore"; variant: "tonal"; enabled: !!root.controller && !root.actionPending; onClicked: root.pick("restore", restoreButton) }
        }
        StyledText { width: parent.width; visible: text !== ""; text: root.messageFor("backup") || root.messageFor("restore"); color: root.feedbackError ? Theme.error : Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.WrapAnywhere }
    }
    ArchiveSection {
        compact: true
        width: parent.width
        title: I18n.trFor(root.pluginId, "Export usage")
        ExportPeriod { id: exportPeriod; width: parent.width; controller: root.controller; queryKey: root.exportQueryKey; initialSelection: root.initialSelection; live: root.live }
        DButton { id: exportButton; maximumWidth: parent.width; buttonHeight: Theme.buttonHeightXS; variant: "tonal"; text: I18n.trFor(root.pluginId, "Export CSV"); iconName: "download"; enabled: !!root.controller && !root.actionPending && exportPeriod.ready; onClicked: root.pick("export", exportButton) }
        StyledText { width: parent.width; visible: text !== ""; text: root.messageFor("export") || exportPeriod.feedback; color: root.feedbackError || exportPeriod.queryFailed ? Theme.error : Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.WrapAnywhere }
    }
    DButton { maximumWidth: parent.width; buttonHeight: Theme.buttonHeightXS; text: I18n.trFor(root.pluginId, "Advanced"); iconName: root.advanced ? "expand_less" : "expand_more"; variant: "text"; onClicked: root.advanced = !root.advanced }
    ArchiveSection {
        compact: true
        width: parent.width
        visible: root.advanced
        title: I18n.trFor(root.pluginId, "Archive storage")
        StyledText { width: parent.width; text: root.controller?.archiveLocation ?? ""; color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.WrapAnywhere }
        DTextField { id: typedPath; width: parent.width; labelText: I18n.trFor(root.pluginId, "File path"); placeholderText: "/home/user/wellbeing.json" }
        Flow {
            width: parent.width; spacing: Theme.spacingS; enabled: !!root.controller && !root.actionPending
            DButton { maximumWidth: parent.width; buttonHeight: Theme.buttonHeightXS; text: I18n.trFor(root.pluginId, "Save backup"); variant: "tonal"; enabled: typedPath.text.startsWith("/"); onClicked: root.execute("backup", typedPath.text) }
            DButton { maximumWidth: parent.width; buttonHeight: Theme.buttonHeightXS; text: I18n.trFor(root.pluginId, "Export CSV"); variant: "tonal"; enabled: typedPath.text.startsWith("/") && exportPeriod.ready; onClicked: root.execute("export", typedPath.text) }
            DButton { maximumWidth: parent.width; buttonHeight: Theme.buttonHeightXS; text: I18n.trFor(root.pluginId, "Restore backup"); variant: "text"; enabled: typedPath.text.startsWith("/"); onClicked: root.execute("restore", typedPath.text) }
        }
        DButton {
            text: I18n.trFor(root.pluginId, "Delete archive"); iconName: "delete"; variant: "text"; danger: true; enabled: !!root.controller && !root.actionPending
            onClicked: confirmAction.showWithOptions({title: I18n.trFor(root.pluginId, "Delete the complete plugin archive?"), message: I18n.trFor(root.pluginId, "Deletes saved usage, app groups and icons. External backups and DMS data remain unchanged. Today's counters may return on the next sync."), confirmText: I18n.trFor(root.pluginId, "Delete archive"), danger: true, onConfirm: () => root.run("clear", "")})
        }
        StyledText { width: parent.width; visible: text !== ""; text: root.messageFor("clear"); color: root.feedbackError ? Theme.error : Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.WrapAnywhere }
    }
}
