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
    property bool needsHistory: true
    property var historyDays: null
    property var bufferedToday: null
    property bool todayReady: false
    property int minimumUpdateInterval: 60000
    property int rolloverDelay: 65000
    property string importedSignature: ""
    property var pending: []
    property var activeTask: null
    property var localClock: () => new Date()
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
        resetSourceSync();
        if (sourceConnected && initialized)
            synchronize();
    }

    Connections {
        target: WellbeingService
        function onRevisionChanged() { root.observeToday(); }
    }

    function initialize() {
        if (initialized || !pluginService || !pluginId)
            return;
        currentDate = localDate();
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
        if (busy)
            return;
        if (pending.length) {
            activeTask = pending[0];
            pending = pending.slice(1);
        } else {
            activeTask = nextSyncTask();
            if (!activeTask)
                return;
        }
        busy = true;
        taskReplied = false;
        worker.stdinEnabled = true;
        worker.running = true;
        helperTimeout.restart();
    }

    // DMS notifications and history use the same DayUsage shape.
    // Sort app IDs in the signature so reordered duplicates are free.
    function daySample(day, date) {
        if (!day || day.date !== date || !Number.isSafeInteger(day.active) || day.active < 0
                || !day.apps || typeof day.apps !== "object" || Array.isArray(day.apps))
            return null;
        const entries = Object.keys(day.apps).sort().map(id => [id, day.apps[id]]);
        let used = 0;
        for (const [id, seconds] of entries) {
            if (!id || id.length > 4096 || !Number.isSafeInteger(seconds) || seconds < 0)
                return null;
            used += seconds;
            if (used > day.active)
                return null;
        }
        return {
            day: {date: date, active: day.active, apps: day.apps},
            signature: JSON.stringify([date, day.active, entries])
        };
    }

    function localDate() { return Format.dateKey(localClock()); }

    function resetSourceSync() {
        sourceGeneration++;
        sourceTimeout.stop();
        historyRetry.stop();
        todayDebounce.stop();
        todayCooldown.stop();
        importing = false;
        needsHistory = true;
        historyDays = null;
        bufferedToday = null;
        todayReady = false;
        importedSignature = "";
    }

    function synchronize() {
        if (updateLocalDate(localDate())) refreshToday();
        if (!initialized || !sourceConnected || !needsHistory || importing || historyDays || rolloverSync.running)
            return;
        importing = true;
        const generation = sourceGeneration;
        const date = currentDate;
        sourceTimeout.restart();
        DMSService.sendRequest("wellbeing.summary", {days: 92}, response => {
            if (generation !== root.sourceGeneration)
                return;
            if (root.updateLocalDate(root.localDate())) {
                root.refreshToday();
                return;
            }
            sourceTimeout.stop();
            importing = false;
            if (!Array.isArray(response?.result?.days)) {
                errorMessage = I18n.trFor(pluginId, "Could not read DMS usage history");
                historyRetry.restart();
                return;
            }
            const days = response.result.days;
            const today = daySample(days.find(day => day?.date === date), date);
            if (!today) {
                errorMessage = I18n.trFor(pluginId, "Could not read DMS usage history");
                historyRetry.restart();
                return;
            }
            // Events already buffered can precede this snapshot, which includes
            // the running segment. Do not feed older counters into reset detection.
            if (bufferedToday && bufferedToday.day.active <= today.day.active) {
                bufferedToday = null;
                todayReady = false;
                todayDebounce.stop();
            }
            historyDays = {days: days, signature: today.signature};
            launchNext.restart();
        });
    }

    function observeToday() {
        if (!initialized || !sourceConnected)
            return;
        if (updateLocalDate(localDate())) refreshToday();
        const sample = daySample(WellbeingService.today, currentDate);
        if (!sample || sample.signature === bufferedToday?.signature)
            return;
        bufferedToday = sample;
        // Start, don't restart, so frequent focus changes cannot starve ingestion.
        if (!todayReady && !todayDebounce.running) todayDebounce.start();
    }

    function nextSyncTask() {
        if (!sourceConnected || rolloverSync.running)
            return null;
        let days, signature;
        if (historyDays) {
            days = historyDays.days;
            signature = historyDays.signature;
            historyDays = null;
        } else if (!needsHistory && todayReady && bufferedToday && !todayCooldown.running) {
            const sample = bufferedToday;
            bufferedToday = null;
            todayReady = false;
            if (sample.signature === importedSignature)
                return null;
            days = [sample.day];
            signature = sample.signature;
            todayCooldown.start();
        } else {
            return null;
        }
        return {key: "ingest", generation: sourceGeneration, full: needsHistory, signature: signature,
            request: {operation: "ingest", today: currentDate, first_day: firstDayOfWeek, days: days}};
    }

    function requestQuery(selection, key) {
        const date = localDate();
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
        resetSourceSync();
        // DMS can credit the final piece of yesterday on its next minute
        // flush. Reconcile both days after that, even when no view is open.
        rolloverSync.restart();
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
        updateLocalDate(localDate());
        requestToday("today");
    }

    function requestAppQuery(appId, selection, key) {
        queryTokens = Object.assign({}, queryTokens, {[key]: selection.request_token});
        enqueue(Object.assign({}, selection, {
            operation: "app_query", app_id: appId,
            today: localDate(), first_day: firstDayOfWeek
        }), key);
    }

    function requestOperation(request, key) {
        queryTokens = Object.assign({}, queryTokens, {[key]: request.request_token});
        enqueue(Object.assign({today: localDate(), first_day: firstDayOfWeek}, request), key);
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
                               today: localDate()}, range || {}), actionToken);
        return actionToken;
    }

    function receive(reply) {
        taskReplied = true;
        if (activeTask.key === "ingest") {
            if (reply.ok && activeTask.generation === sourceGeneration) {
                importedSignature = activeTask.signature;
                needsHistory = false;
            } else if (!reply.ok) {
                retryIngest();
            }
        }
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
            if (["clear", "restore"].includes(activeTask.request.operation)) {
                resetSourceSync();
                synchronize();
            }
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
    function retryIngest() {
        if (activeTask?.key !== "ingest" || activeTask.generation !== sourceGeneration)
            return;
        // A lost reply may come after a committed transaction. Re-read the
        // authoritative source rather than retrying an outdated row.
        resetSourceSync();
        if (sourceConnected) historyRetry.restart();
    }

    Timer {
        interval: 15000
        running: root.initialized
        repeat: true
        onTriggered: if (root.updateLocalDate(root.localDate())) root.refreshToday()
    }
    Timer { id: rolloverSync; interval: root.rolloverDelay; onTriggered: root.synchronize() }
    Timer { id: historyRetry; interval: 60000; onTriggered: root.synchronize() }
    // DMS can emit on every focus change. Batch those events without
    // starting the helper more than once a minute during normal tracking.
    Timer { id: todayCooldown; interval: root.minimumUpdateInterval; onTriggered: launchNext.restart() }
    Timer {
        id: todayDebounce
        interval: 5000
        onTriggered: {
            root.todayReady = !!root.bufferedToday;
            launchNext.restart();
        }
    }
    Timer {
        id: sourceTimeout
        interval: 15000
        onTriggered: {
            root.sourceGeneration++;
            root.importing = false;
            root.errorMessage = I18n.trFor(root.pluginId, "DMS history request timed out");
            historyRetry.restart();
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
            if (!root.taskReplied) root.retryIngest();
            if (!root.taskReplied && root.activeTask?.key.startsWith("action:"))
                root.actionFailed(root.activeTask.request.operation, root.errorMessage || I18n.trFor(root.pluginId, "Archive operation failed"), root.activeTask.key);
            if (root.activeTask?.key === "today") root.startupSettled = true;
            root.busy = false;
            launchNext.restart();
        }
    }
}
