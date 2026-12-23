// Opens, reuses and gives up the app's window, for the dashboard, the launcher and `dms ipc`. The window is loaded with its
// first opening and released once it is closed, so a closed app costs nothing. Depends on InsightsWindow.qml.
import QtQuick
import Quickshell.Io
import qs.Services

Item {
    id: root
    property var controller: null
    property bool created: false
    property bool requested: false
    property string appId: ""
    property string page: ""
    readonly property var window: loader.item

    // Opens on today's overview, on one app, or on a page of the app.
    function open(app, section) {
        appId = app || "";
        page = section || "";
        PopoutService.closeDankDash();
        if (window) {
            requested = false;
            window.showWindow(appId, page);
        } else {
            requested = true;
            created = true;
        }
    }
    function close() {
        requested = false;
        if (window) window.visible = false;
        else created = false;
    }

    Loader {
        id: loader
        active: root.created
        asynchronous: true
        source: active ? Qt.resolvedUrl("InsightsWindow.qml") : ""
        onLoaded: {
            root.window.pluginId = root.controller.pluginId;
            root.window.pluginService = root.controller.pluginService;
            if (root.requested) {
                root.requested = false;
                root.window.showWindow(root.appId, root.page);
            }
        }
    }
    Connections {
        target: root.window
        ignoreUnknownSignals: true
        function onReleaseRequested() { release.restart(); }
    }
    Timer { id: release; interval: 0; onTriggered: if (!root.requested && !root.window?.visible) root.created = false }

    IpcHandler {
        target: "wellbeing-insights"
        function open(): string { root.open(); return "Digital Activity window opened"; }
        function openApp(appId: string): string { root.open(appId); return "App statistics requested"; }
        function openPage(page: string): string { root.open("", page); return "Page requested"; }
        function close(): string { root.close(); return "Digital Activity window closed"; }
        function toggle(): string { return root.requested || root.window?.visible ? close() : open(); }
        function status(): string { return root.window?.visible ? "open" : "closed"; }
        function diagnostics(): string { return JSON.stringify(root.controller.diagnostics()); }
    }
}
