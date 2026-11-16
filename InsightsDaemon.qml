// Owns DMS imports and serialized helper calls so every surface shares one archive writer.
import QtQuick
import Quickshell.Io
import qs.Common
import qs.Services
import "Format.js" as Format

Item {
    id: root
    property string pluginId: ""
    property var pluginService: null
    property var results: ({})
    property string lastSync: ""
    property string errorMessage: ""
    property string actionMessage: ""
    property bool busy: false
    property bool importing: false
    property bool initialized: false
    property int sourceGeneration: 0
    property var pending: []
    property var activeTask: null
    property string currentDate: Format.dateKey(new Date())
    property bool windowCreated: false
    readonly property var independentWindow: wellbeingWindow.item
    readonly property bool sourceAvailable: WellbeingService.available
    readonly property bool tracking: WellbeingService.tracking
    readonly property bool sourceConnected: sourceAvailable && tracking
    readonly property int firstDayOfWeek: SettingsData.firstDayOfWeek >= 7 || SettingsData.firstDayOfWeek < 0 ? Qt.locale().firstDayOfWeek % 7 : SettingsData.firstDayOfWeek
    readonly property string helperPath: decodeURIComponent(Qt.resolvedUrl("helper/main.py").toString().replace(/^file:\/\//, ""))

    onPluginServiceChanged: initialize()
    onPluginIdChanged: initialize()
    Component.onCompleted: initialize()
    onSourceConnectedChanged: {
        sourceGeneration++;
        sourceTimeout.stop();
        importing = false;
        if (sourceConnected && initialized)
            synchronize();
    }

    function initialize() {
        if (initialized || !pluginService || !pluginId)
            return;
        initialized = true;
        pluginService.setGlobalVar(pluginId, "controller", root);
        enqueue({operation: "status"}, "status");
        refreshToday();
        synchronize();
    }

    function enqueue(request, key) {
        // Coalesce rapid filter changes without allowing concurrent SQLite operations.
        pending = pending.filter(task => task.key !== key).concat([{request: request, key: key}]);
        launchNext.restart();
    }

    function runNext() {
        if (busy || pending.length === 0)
            return;
        activeTask = pending[0];
        pending = pending.slice(1);
        busy = true;
        worker.stdinEnabled = true;
        worker.running = true;
        helperTimeout.restart();
    }

    function synchronize() {
        const date = Format.dateKey(new Date());
        if (date !== currentDate) {
            currentDate = date;
            refreshToday();
        }
        if (!initialized || !sourceConnected || importing || busy)
            return;
        importing = true;
        const generation = sourceGeneration;
        sourceTimeout.restart();
        DMSService.sendRequest("wellbeing.summary", {days: 92}, response => {
            if (generation !== root.sourceGeneration)
                return;
            sourceTimeout.stop();
            importing = false;
            if (!response?.result || !Array.isArray(response.result.days)) {
                errorMessage = I18n.trFor(pluginId, "Could not read DMS usage history");
                return;
            }
            enqueue({operation: "ingest", today: Format.dateKey(new Date()), days: response.result.days}, "ingest");
        });
    }

    function requestQuery(selection, key) {
        enqueue(Object.assign({}, selection, {
            operation: "query", today: Format.dateKey(new Date()), first_day: firstDayOfWeek
        }), key || "selection");
    }

    function refreshToday() {
        requestQuery({kind: "day", anchor: Format.dateKey(new Date())}, "today");
    }

    function openWindow() {
        windowCreated = true;
        if (independentWindow) independentWindow.showWindow();
    }

    function closeWindow() {
        if (independentWindow) independentWindow.visible = false;
    }

    Loader {
        id: wellbeingWindow
        active: root.windowCreated
        source: active ? Qt.resolvedUrl("ui/v0_4_0/InsightsWindow.qml") : ""
        onLoaded: {
            root.independentWindow.pluginId = root.pluginId;
            root.independentWindow.pluginService = root.pluginService;
            root.independentWindow.showWindow();
        }
    }

    IpcHandler {
        target: "wellbeing-insights"
        function open(): string { root.openWindow(); return "Digital Wellbeing window opened"; }
        function close(): string { root.closeWindow(); return "Digital Wellbeing window closed"; }
        function toggle(): string {
            if (root.independentWindow?.visible) return close();
            return open();
        }
        function status(): string { return root.independentWindow?.visible ? "open" : "closed"; }
    }

    function runAction(operation, path, confirmed, range) {
        actionMessage = "";
        enqueue(Object.assign({operation: operation, path: path, confirm: confirmed,
                               today: Format.dateKey(new Date())}, range || {}), "action");
    }

    function receive(reply) {
        helperTimeout.stop();
        if (!reply.ok) {
            errorMessage = reply.error || I18n.trFor(pluginId, "Archive operation failed");
            return;
        }
        errorMessage = "";
        const result = reply.result;
        if (activeTask.key === "ingest" || activeTask.key === "status")
            lastSync = result.last_sync || "";
        if (activeTask.request.operation === "query") {
            lastSync = result.last_sync || "";
            const next = Object.assign({}, results);
            next[activeTask.key] = result;
            results = next;
        }
        if (activeTask.key === "ingest" || activeTask.key === "action") {
            refreshToday();
            archiveChanged();
        }
        if (activeTask.key === "action") {
            actionMessage = result.path || result.recovery_backup || I18n.trFor(pluginId, "Done");
            if (activeTask.request.operation === "clear")
                lastSync = "";
        }
    }

    signal archiveChanged()

    Timer { id: launchNext; interval: 0; onTriggered: root.runNext() }
    Timer {
        interval: 60000
        running: root.initialized
        repeat: true
        onTriggered: root.synchronize()
    }
    Timer {
        id: sourceTimeout
        interval: 15000
        onTriggered: {
            root.sourceGeneration++;
            root.importing = false;
            root.errorMessage = I18n.trFor(root.pluginId, "DMS history request timed out");
        }
    }
    Timer {
        id: helperTimeout
        interval: 30000
        onTriggered: {
            root.errorMessage = I18n.trFor(root.pluginId, "Archive operation timed out");
            worker.running = false;
        }
    }
    Process {
        id: worker
        command: ["python3", root.helperPath]
        onStarted: {
            write(JSON.stringify(root.activeTask.request));
            stdinEnabled = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.receive(JSON.parse(text)); }
                catch (error) { root.errorMessage = String(error); }
            }
        }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => {
            helperTimeout.stop();
            if (exitCode !== 0 && !root.errorMessage)
                root.errorMessage = I18n.trFor(root.pluginId, "Python helper could not complete the operation");
            root.busy = false;
            launchNext.restart();
        }
    }
}
