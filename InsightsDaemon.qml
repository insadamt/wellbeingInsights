// Owns DMS imports and serialized helper calls so every surface shares one archive writer.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import "Format.js" as Format
import "ui/v0_8_7/TodayCache.js" as TodayCache
import "ui/v0_8_7" as UI

Item {
    id: root
    property string pluginId: ""
    property var pluginService: null
    property var results: ({})
    property string lastSync: ""
    property string errorMessage: ""
    property string actionMessage: ""
    property bool busy: false
    property bool taskReplied: false
    property int actionSerial: 0
    property bool importing: false
    property bool initialized: false
    property int sourceGeneration: 0
    property var pending: []
    property var activeTask: null
    property string currentDate: Format.dateKey(new Date())
    property bool windowCreated: false
    property bool windowRequested: false
    property string pendingAppId: ""
    property bool startupSettled: false
    property int archiveRevision: 0
    property int todayRevision: -1
    property var todayWaiters: ({})
    property var queryTokens: ({})
    readonly property var todaySnapshot: TodayCache.snapshot(results.today, currentDate)
    readonly property var independentWindow: wellbeingWindow.item
    readonly property bool sourceAvailable: WellbeingService.available
    readonly property bool tracking: WellbeingService.tracking
    readonly property bool sourceConnected: sourceAvailable && tracking
    readonly property int firstDayOfWeek: SettingsData.firstDayOfWeek >= 7 || SettingsData.firstDayOfWeek < 0 ? Qt.locale().firstDayOfWeek % 7 : SettingsData.firstDayOfWeek
    readonly property string archiveLocation: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/dms/plugins/wellbeingInsights/archive.sqlite3"
    readonly property string helperPath: decodeURIComponent(Qt.resolvedUrl("helper/main.py").toString().replace(/^file:\/\//, ""))

    onPluginServiceChanged: initialize()
    onPluginIdChanged: initialize()
    onFirstDayOfWeekChanged: if (initialized) snapshotPump.restart()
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
        refreshToday();
        synchronize();
        capture.refresh();
        snapshotPump.restart();
    }

    function enqueue(request, key, revision) {
        // Coalesce rapid filter changes without allowing concurrent SQLite operations.
        const task = {request: request, key: key, revision: revision ?? archiveRevision};
        const tasks = pending.filter(item => item.key !== key);
        const background = item => ["snapshot_work", "catalog_sources", "catalog_update"].includes(item.request.operation);
        const index = background(task) ? tasks.length : tasks.findIndex(background);
        tasks.splice(index < 0 ? tasks.length : index, 0, task);
        pending = tasks;
        launchNext.restart();
    }

    function runNext() {
        if (busy || pending.length === 0)
            return;
        activeTask = pending[0];
        pending = pending.slice(1);
        busy = true;
        taskReplied = false;
        worker.stdinEnabled = true;
        worker.running = true;
        helperTimeout.restart();
    }

    function synchronize() {
        const date = Format.dateKey(new Date());
        if (updateLocalDate(date)) refreshToday();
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
            enqueue({operation: "ingest", today: Format.dateKey(new Date()), first_day: firstDayOfWeek, days: response.result.days}, "ingest");
        });
    }

    function requestQuery(selection, key) {
        const date = Format.dateKey(new Date());
        updateLocalDate(date);
        key = key || "selection";
        queryTokens = Object.assign({}, queryTokens, {[key]: selection.request_token});
        if (TodayCache.isToday(selection, date)) {
            requestToday(key, selection.request_token);
            return;
        }
        const waiters = Object.assign({}, todayWaiters);
        delete waiters[key];
        todayWaiters = waiters;
        enqueue(Object.assign({}, selection, {
            operation: "query", today: date, first_day: firstDayOfWeek
        }), key);
    }

    function updateLocalDate(date) {
        if (date === currentDate) return false;
        const next = Object.assign({}, results);
        delete next.today;
        for (const key of Object.keys(todayWaiters)) delete next[key];
        results = next;
        todayWaiters = {};
        todayRevision = -1;
        pending = pending.filter(task => task.key !== "today");
        currentDate = date;
        if (initialized) snapshotPump.restart();
        return true;
    }

    function publishToday(result) {
        const next = Object.assign({}, results, {today: result});
        for (const key of Object.keys(todayWaiters))
            next[key] = Object.assign({}, result, {request_token: todayWaiters[key]});
        results = next;
    }

    function requestToday(key, token) {
        // One canonical query serves every view; tokens belong to subscribers, not cached data.
        if (key !== "today") {
            todayWaiters = Object.assign({}, todayWaiters, {[key]: token});
            pending = pending.filter(task => task.key !== key);
            if (todaySnapshot) {
                const next = Object.assign({}, results);
                next[key] = Object.assign({}, todaySnapshot, {request_token: token});
                results = next;
            }
        }
        if (todaySnapshot && todayRevision === archiveRevision) return;
        const matches = task => task?.key === "today" && task.request.today === currentDate && task.revision === archiveRevision;
        if ((busy && matches(activeTask)) || pending.some(matches)) return;
        enqueue({operation: "query", kind: "day", anchor: currentDate, today: currentDate,
                 first_day: firstDayOfWeek}, "today", archiveRevision);
    }

    function refreshToday() {
        updateLocalDate(Format.dateKey(new Date()));
        requestToday("today");
    }

    function requestAppQuery(appId, selection, key) {
        queryTokens = Object.assign({}, queryTokens, {[key]: selection.request_token});
        enqueue(Object.assign({}, selection, {
            operation: "app_query", app_id: appId,
            today: Format.dateKey(new Date()), first_day: firstDayOfWeek
        }), key);
    }

    function requestOperation(request, key) {
        queryTokens = Object.assign({}, queryTokens, {[key]: request.request_token});
        enqueue(Object.assign({today: Format.dateKey(new Date()), first_day: firstDayOfWeek}, request), key);
    }

    function openWindow(appId) {
        pendingAppId = appId || "";
        windowRequested = true;
        windowCreated = true;
        PopoutService.closeDankDash();
        if (independentWindow) { windowRequested = false; independentWindow.showWindow(pendingAppId); }
    }

    function closeWindow() {
        windowRequested = false;
        if (independentWindow) independentWindow.visible = false;
        else windowCreated = false;
    }

    Loader {
        id: wellbeingWindow
        active: root.windowCreated
        asynchronous: true
        source: active ? Qt.resolvedUrl("ui/v0_8_7/InsightsWindow.qml") : ""
        onLoaded: {
            root.independentWindow.pluginId = root.pluginId;
            root.independentWindow.pluginService = root.pluginService;
            if (root.windowRequested) {
                root.windowRequested = false;
                root.independentWindow.showWindow(root.pendingAppId);
            }
        }
    }
    Connections {
        target: root.independentWindow
        ignoreUnknownSignals: true
        function onReleaseRequested() { releaseWindow.restart(); }
    }
    Timer { id: releaseWindow; interval: 0; onTriggered: if (!root.windowRequested && !root.independentWindow?.visible) root.windowCreated = false }

    IpcHandler {
        target: "wellbeing-insights"
        function open(): string { root.openWindow(); return "Digital Wellbeing window opened"; }
        function openApp(appId: string): string { root.openWindow(appId); return "App statistics requested"; }
        function close(): string { root.closeWindow(); return "Digital Wellbeing window closed"; }
        function toggle(): string {
            if (root.windowRequested || root.independentWindow?.visible) return close();
            return open();
        }
        function status(): string { return root.independentWindow?.visible ? "open" : "closed"; }
        function diagnostics(): string {
            return JSON.stringify({busy: root.busy, operation: root.activeTask?.request.operation,
                pending: root.pending.map(task => task.request.operation), error: root.errorMessage,
                lastSync: root.lastSync, todayReady: !!root.todaySnapshot,
                windowCreated: root.windowCreated});
        }
    }

    function runAction(operation, path, confirmed, range) {
        actionMessage = "";
        const actionToken = "action:" + (++actionSerial);
        enqueue(Object.assign({operation: operation, path: path, confirm: confirmed,
                               today: Format.dateKey(new Date())}, range || {}), actionToken);
        return actionToken;
    }

    function receive(reply) {
        taskReplied = true;
        helperTimeout.stop();
        if (!reply.ok) {
            if (activeTask.key === "today") startupSettled = true;
            errorMessage = reply.error || I18n.trFor(pluginId, "Archive operation failed");
            if (activeTask.key.startsWith("action:")) actionFailed(activeTask.request.operation, errorMessage, activeTask.key);
            return;
        }
        errorMessage = "";
        const result = reply.result;
        if (activeTask.request.operation === "dismiss_suggestion") catalogChanged();
        if (activeTask.key === "catalogSources") {
            capture.consume(result, activeTask.request.capture_generation);
            return;
        }
        if (activeTask.key === "catalogUpdate") {
            if (result.updated) { archiveRevision++; todayRevision = -1; refreshToday(); catalogChanged(); archiveChanged(); }
            return;
        }
        if (activeTask.key === "snapshotWork") {
            if (result.more) snapshotPump.restart();
            return;
        }
        if (activeTask.key === "ingest" || activeTask.key === "status")
            if (result.last_sync) lastSync = result.last_sync;
        if (["query", "app_query", "app_list", "catalog_list", "suggestions", "merge_preview"].includes(activeTask.request.operation)) {
            if (result.last_sync) lastSync = result.last_sync;
            if (activeTask.key === "today") {
                startupSettled = true;
                if (activeTask.revision === archiveRevision && TodayCache.snapshot(result, currentDate)) {
                    todayRevision = archiveRevision;
                    publishToday(result);
                }
            } else if (result.request_token === queryTokens[activeTask.key]) {
                const next = Object.assign({}, results);
                next[activeTask.key] = result;
                results = next;
            }
        }
        const mutated = activeTask.key === "ingest" ? result.changed_dates?.length > 0 : ["clear", "restore", "merge", "undo_merge"].includes(activeTask.request.operation);
        if (mutated) {
            archiveRevision++;
            todayRevision = -1;
            if (["clear", "restore", "merge", "undo_merge"].includes(activeTask.request.operation)) { results = {}; catalogChanged(); }
            refreshToday();
            archiveChanged();
            snapshotPump.restart();
        }
        if (activeTask.key === "ingest" && result.new_sources || ["clear", "restore"].includes(activeTask.request.operation)) capture.refresh();
        if (activeTask.key.startsWith("action:")) {
            actionMessage = result.path || result.recovery_backup || I18n.trFor(pluginId, "Done");
            if (activeTask.request.operation === "clear")
                lastSync = "";
            actionCompleted(activeTask.request.operation, result, activeTask.key);
        }
    }

    signal actionCompleted(string operation, var result, string requestToken)
    signal actionFailed(string operation, string message, string requestToken)
    signal archiveChanged()
    signal catalogChanged()

    UI.CatalogCapture { id: capture; controller: root }
    Timer { id: snapshotPump; interval: 200; onTriggered: root.enqueue({operation: "snapshot_work", today: root.currentDate, first_day: root.firstDayOfWeek}, "snapshotWork") }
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
            if (exitCode !== 0 && !root.errorMessage && !root.taskReplied)
                root.errorMessage = I18n.trFor(root.pluginId, "Python helper could not complete the operation");
            if (!root.taskReplied && root.activeTask?.key.startsWith("action:"))
                root.actionFailed(root.activeTask.request.operation, root.errorMessage || I18n.trFor(root.pluginId, "Archive operation failed"), root.activeTask.key);
            if (root.activeTask?.key === "today") root.startupSettled = true;
            root.busy = false;
            launchNext.restart();
        }
    }
}
