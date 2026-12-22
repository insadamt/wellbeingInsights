// Backup, restore, export and deletion of the archive: asks for a file, runs the daemon's action and remembers how
// each one ended, so its own row can say so. Depends on ArchiveFilePicker.qml and runAction.
import QtQuick
import Quickshell
import qs.Common
import "Presentation.js" as Dates

Item {
    id: root
    visible: false
    property var controller: null
    property string today: ""
    property string running: ""
    property string token: ""
    // {operation: {text, fault}} of the last run.
    property var outcomes: ({})
    property var range: null
    signal restoreChosen(string path)
    signal archiveReplaced()
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function shortPath(path) { const home = Quickshell.env("HOME"); return home && path.startsWith(home + "/") ? "~" + path.slice(home.length) : path; }
    function report(operation, text, fault) { outcomes = Object.assign({}, outcomes, {[operation]: {text: text, fault: fault}}); }
    function text(operation) { return running === operation ? tr("Working…") : outcomes[operation]?.text ?? ""; }
    function failed(operation) { return running !== operation && (outcomes[operation]?.fault ?? false); }
    function pick(operation, dates) {
        range = dates ?? null;
        picker.show(operation, operation === "backup" ? tr("Save backup") : operation === "restore" ? tr("Choose a backup") : tr("Export app usage"),
                    operation === "backup" ? "wellbeing-" + today + ".json" : operation === "export" ? "wellbeing-" + today + ".csv" : "");
    }
    function run(operation, path, fields) {
        if (!controller || running !== "") return;
        running = operation;
        token = controller.runAction(operation, path, operation === "restore" || operation === "clear", fields ?? {});
    }
    function cancel() { picker.cancel(); }

    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onActionCompleted(operation, result, key) {
            if (key !== root.token || root.running === "") return;
            root.running = "";
            root.report(operation, operation === "clear" ? root.tr("Everything was deleted") : operation === "restore" ? root.tr("Restored. The archive before it: %1").arg(root.shortPath(result.recovery_backup ?? ""))
                : root.tr("Saved: %1").arg(root.shortPath(result.path ?? "")), false);
            if (operation === "clear" || operation === "restore") root.archiveReplaced();
        }
        function onActionFailed(operation, message, key) { if (key === root.token && root.running !== "") { root.running = ""; root.report(operation, message, true); } }
    }
    ArchiveFilePicker {
        id: picker
        onChosen: (operation, path) => {
            if (!path.startsWith("/")) root.report(operation, root.tr("Choose a file in a folder of this computer"), true);
            else if (operation === "restore") root.restoreChosen(path);
            else root.run(operation, path, operation === "export" ? root.range : {});
        }
    }
}
