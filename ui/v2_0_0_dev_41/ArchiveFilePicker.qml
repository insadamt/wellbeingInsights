// Lazy DMS open/save picker for archive actions; depends on the host file browser and restores focus on completion.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Modals.FileBrowser

Item {
    id: root
    property string operation: ""
    property bool saving: false
    property string suggestedName: ""
    property string pickerTitle: ""
    readonly property bool opened: dialog.active
    signal chosen(string operation, string path)
    signal dismissed()
    function show(operation, title, name) {
        root.operation = operation;
        saving = operation !== "restore" && operation !== "icon";
        pickerTitle = title;
        suggestedName = name;
        dialog.active = true;
    }
    function cancel() { dialog.modal?.close(); release.restart(); }
    Timer { id: release; interval: 0; onTriggered: { dialog.active = false; root.dismissed(); } }
    Loader {
        id: dialog
        readonly property FileBrowserSurfaceModal modal: item as FileBrowserSurfaceModal
        active: false
        onLoaded: modal.open()
        sourceComponent: FileBrowserSurfaceModal {
            browserTitle: root.pickerTitle
            browserType: "wellbeingArchive"
            mode: root.saving ? "save" : "open"
            defaultName: root.suggestedName
            filters: root.operation === "icon" ? ["*.png", "*.svg", "*.webp", "*.jpg", "*.jpeg", "*.ico", "*.xpm"] : root.operation === "export" ? ["*.csv"] : ["*.json"]
            onAccepted: paths => {
                if (paths.length) root.chosen(root.operation, paths[0]);
                release.restart();
            }
            onRejected: release.restart()
        }
    }
}
