// The one place that talks to the archive: every recorder, the window, the dashboard and the settings ask it, and it
// publishes the reports they read and says what changed. How things are recorded, saved and asked lives in the components
// it wires together at the end.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "Format.js" as Format
import "ui/v2_0_0_dev_36/TodayCache.js" as TodayCache
import "ui/v2_0_0_dev_36" as UI

Item {
    id: root
    property string pluginId: ""
    property var pluginService: null
    // ===== What the parts below hold =====
    property alias busy: helpers.busy
    property alias pending: helpers.pending
    property alias activeTask: helpers.active
    readonly property alias helperStarts: helpers.starts
    readonly property alias screenTimeSync: screenTime
    property alias minimumUpdateInterval: screenTime.saveEvery
    property alias rolloverDelay: screenTime.rolloverDelay
    property alias metric: preferences.metric
    property alias keyboardTracking: preferences.tracksDevices
    property alias keyboardInterval: preferences.interval
    readonly property alias changeStyle: preferences.changeStyle
    readonly property alias compareWith: preferences.compareWith
    property alias excludedKeyboardDevices: preferences.excludedKeyboards
    readonly property alias independentWindow: host.window
    readonly property alias windowCreated: host.created
    readonly property alias windowRequested: host.requested
    // ===== Reports and state =====
    property var results: ({})
    property string lastSync: ""
    property string errorMessage: ""
    property string actionMessage: ""
    property int actionSerial: 0
    property bool complete: false
    property bool initialized: false
    property var localClock: () => new Date()
    property string currentDate: Format.dateKey(new Date())
    property bool startupSettled: false
    property int archiveRevision: 0
    property int todayRevision: -1
    property var todayWaiters: ({})
    property var queryTokens: ({})
    // The question behind each published report, so a reopened page can show its last answer while it asks again.
    property var answers: ({})
    // Grows with everything recorded or changed, so an answer older than the last growth is known to be stale.
    property int evidence: 0
    readonly property var todaySnapshot: TodayCache.snapshot(results.today, currentDate)
    readonly property var dashboardSnapshot: metric === "screen_time" ? todaySnapshot
        : results.activityDashboard?.metric === metric ? TodayCache.snapshot(results.activityDashboard, currentDate) : null
    readonly property bool sourceAvailable: WellbeingService.available
    readonly property bool tracking: WellbeingService.tracking
    readonly property bool sourceConnected: sourceAvailable && tracking
    readonly property int firstDayOfWeek: SettingsData.firstDayOfWeek >= 7 || SettingsData.firstDayOfWeek < 0 ? Qt.locale().firstDayOfWeek % 7 : SettingsData.firstDayOfWeek
    readonly property string archiveLocation: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/dms/plugins/wellbeingInsights/archive.sqlite3"
    readonly property string keyboardState: keyboard.state
    readonly property var keyboardConnected: keyboard.connected
    readonly property var pointingConnected: keyboard.pointing?.map(device => device.id) ?? null
    readonly property string deviceSession: keyboard.session
    readonly property string pointingState: keyboard.pointingState === "ready"
        ? !keyboard.pointingMetrics ? "update_required" : keyboard.pointingReaders.length ? "tracking" : "no_reader"
        : keyboard.pointingState
    readonly property string screenState: keyboardTracking ? screens.state : "disabled"
    readonly property string screenSession: keyboardTracking && screens.providerState === "tracking" ? screens.session : ""
    readonly property bool screenProviderBusy: screens.providerBusy
    readonly property var screenProviderError: screens.providerError
    property int deviceObservationSerial: 0
    readonly property string helperPath: decodeURIComponent(Qt.resolvedUrl("helper/main.py").toString().replace(/^file:\/\//, ""))

    onPluginServiceChanged: initialize()
    onPluginIdChanged: initialize()
    onFirstDayOfWeekChanged: if (initialized) snapshotPump.restart()
    onCompareWithChanged: if (initialized) compareAgain()
    Component.onCompleted: { complete = true; initialize(); }

    // DMS sets the service while the daemon is being created; its parts can only be used once all of them exist.
    function initialize() {
        if (initialized || !complete || !pluginService || !pluginId) return;
        currentDate = localDate();
        preferences.load();
        initialized = true;
        pluginService.setGlobalVar(pluginId, "controller", root);
        refreshToday();
        screenTime.start();
        capture.refresh();
        snapshotPump.restart();
    }

    function setKeyboardTracking(value) {
        preferences.setTracksDevices(value);
        screensChanged();
        devicesChanged();
    }
    function setKeyboardInterval(value) { preferences.setInterval(value); }
    function selectMetric(value) { preferences.setMetric(value); }
    function setChangeStyle(value) { preferences.setChangeStyle(value); }
    function setCompareWith(value) { preferences.setCompareWith(value); }
    function retryKeyboard() { keyboard.retry(); }
    function enableScreenProvider() { screens.enableProvider(); }

    // ============================================================
    // Asking
    // ============================================================
    function enqueue(request, key, revision) { helpers.enqueue({request: request, key: key, revision: revision ?? archiveRevision}); }
    function runNext() { helpers.next(); }
    // What every report has to know: the day, the first weekday, and what a running period is compared with.
    function frame(date) { return {today: date, first_day: firstDayOfWeek, compare: compareWith}; }

    // Counts and today's screen time are saved before something reads them.
    function saveFirst(task) {
        const operation = task?.request.operation, wholeArchive = ["backup", "restore", "clear"].includes(operation);
        const write = activityBatch.nextWrite(wholeArchive || ["openings", "switches"].includes(task?.request.metric));
        if (write) return {key: "activityWrite", request: write};
        if (wholeArchive && activityBatch.waitingToRetry) {
            Qt.callLater(() => actionFailed(operation, I18n.trFor(pluginId, "Activity has not been saved yet. Try again shortly."), task.key));
            return false;
        }
        return ["backup", "export", "app_query"].includes(operation) ? screenTime.flush() : null;
    }

    function localDate() { return Format.dateKey(localClock()); }

    function requestQuery(selection, key) {
        const date = localDate();
        updateLocalDate(date);
        key = key || "selection";
        queryTokens = Object.assign({}, queryTokens, {[key]: selection.request_token});
        if ((selection.metric ?? "screen_time") === "screen_time" && TodayCache.isToday(selection, date)) {
            requestToday(key, selection.request_token);
            return;
        }
        const waiters = Object.assign({}, todayWaiters);
        delete waiters[key];
        todayWaiters = waiters;
        enqueue(Object.assign({}, selection, {operation: "query"}, frame(date)), key);
    }

    function updateLocalDate(date) {
        if (date === currentDate) return false;
        const previous = currentDate, next = Object.assign({}, results);
        delete next.today;
        for (const key of Object.keys(todayWaiters)) delete next[key];
        results = next;
        todayWaiters = {};
        todayRevision = -1;
        pending = pending.filter(task => task.key !== "today");
        currentDate = date;
        if (activitySource.observing) activityBatch.observe(date);
        screenTime.dayChanged(previous);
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
        enqueue(Object.assign({operation: "query", kind: "day", anchor: currentDate, live_basis: true}, frame(currentDate)), "today", archiveRevision);
    }

    function refreshDashboard() {
        if (metric === "screen_time") { refreshToday(); return; }
        updateLocalDate(localDate());
        requestQuery({kind: "day", anchor: currentDate, metric: metric,
                      request_token: metric + ":" + currentDate}, "activityDashboard");
    }

    // Every report on its way or on show was compared the other way; the revision drops the first, the signal asks again.
    function compareAgain() {
        archiveRevision++;
        todayRevision = -1;
        refreshDashboard();
        archiveChanged();
    }

    function refreshToday() {
        updateLocalDate(localDate());
        requestToday("today");
    }

    function requestAppQuery(appId, selection, key) {
        queryTokens = Object.assign({}, queryTokens, {[key]: selection.request_token});
        enqueue(Object.assign({}, selection, {operation: "app_query", app_id: appId}, frame(localDate())), key);
    }

    function requestOperation(request, key) {
        if (["device_catalog", "pointing_query", "screen_query"].includes(request.operation))
            request = Object.assign({}, request, {session: keyboard.session, screen_session: screenSession});
        if (request.operation === "keyboard_query")
            request = Object.assign({}, request, {excluded_devices: excludedKeyboardDevices, session: keyboard.session});
        queryTokens = Object.assign({}, queryTokens, {[key]: request.request_token});
        enqueue(Object.assign(frame(localDate()), request), key);
    }

    // Opens on today's overview, on one app, or on a page of the app.
    function openWindow(appId, page) { host.open(appId, page); }
    function closeWindow() { host.close(); }
    function diagnostics() {
        return {busy: busy, operation: activeTask?.request.operation, pending: pending.map(task => task.request.operation), error: errorMessage,
            lastSync: lastSync, deviceCollectorState: keyboard.state, pointingState: pointingState, screenState: screenState,
            refreshInterval: keyboardInterval, helperStarts: helperStarts, todayReady: !!todaySnapshot, windowCreated: windowCreated};
    }

    function runAction(operation, path, confirmed, range) {
        actionMessage = "";
        const actionToken = "action:" + (++actionSerial);
        const request = Object.assign({operation: operation, path: path, confirm: confirmed,
                                      today: localDate()}, range || {});
        // The safety copy a restore makes keeps the present settings, like any other backup.
        if (["backup", "restore"].includes(operation)) request.settings = preferences.carried();
        if (operation === "device_add") {
            request.session = keyboard.session;
            request.screen_session = screenSession;
        }
        if (["backup", "restore", "clear", "keyboard_delete", "device_delete"].includes(operation)) keyboard.archive(request, actionToken);
        else enqueue(request, actionToken);
        return actionToken;
    }

    // ============================================================
    // Answers
    // ============================================================
    readonly property var reports: ["query", "app_query", "app_list", "catalog_list", "suggestions", "merge_preview", "merged_groups", "keyboard_query", "pointing_catalog", "pointing_query",
        "screen_query", "overview_query", "device_catalog", "network_query", "ai_query", "ai_accounts", "status", "backup_check"]
    // Changes that touch every report, not just the days they name.
    readonly property var overhauls: ["clear", "restore", "merge", "undo_merge", "update_group", "remove_group_member"]

    function receive(reply) {
        const task = activeTask, operation = task.request.operation, result = reply.result;
        if (operation === "device_observe") {
            if (reply.ok && task.request.session === keyboard.session) keyboard.configure(result.approved, result.approved_pointers);
            if (reply.ok) devicesChanged();
            else errorMessage = reply.error;
            return;
        }
        if (task.key === "screenWrite") { screens.completed(reply.ok, result); return; }
        if (["keyboardBegin", "keyboardWrite"].includes(task.key)) { keyboard.completed(task, reply.ok, result); return; }
        if (task.key === "ingest") {
            if (reply.ok) screenTime.answered(task, result);
            else screenTime.failed(task);
        }
        if (task.key === "activityWrite") {
            if (!reply.ok) activityBatch.failed();
            else {
                activityBatch.acknowledged();
                if (result.new_sources || result.duplicate) { capture.refresh(); catalogChanged(); }
                if (result.changed_dates?.length) activityChanged();
            }
        }
        if (!reply.ok) { refused(task, reply.error || I18n.trFor(pluginId, "Archive operation failed")); return; }
        errorMessage = "";
        if (task.key === "catalogSources") { capture.consume(result, task.request.capture_generation); return; }
        if (task.key === "snapshotWork") { if (result.more) snapshotPump.restart(); return; }
        if (operation === "dismiss_suggestion") catalogChanged();
        if (result.last_sync && (task.key === "ingest" || reports.includes(operation))) lastSync = result.last_sync;
        if (reports.includes(operation)) publish(task, result);
        noteChange(task, result);
        if (task.key.startsWith("action:")) finishAction(task, result);
    }

    // A failed report or a wrong file is told where it was asked for, not in the archive's shared error line.
    function refused(task, message) {
        const operation = task.request.operation, action = task.key.startsWith("action:");
        if (["network_query", "backup_check"].includes(operation) || operation.startsWith("ai_")) {
            actionFailed(operation, message, action ? task.key : task.request.request_token);
            return;
        }
        if (task.key === "today") startupSettled = true;
        errorMessage = message;
        if (action) actionFailed(operation, message, task.key);
    }

    function publish(task, result) {
        if (task.key === "today") {
            startupSettled = true;
            if (task.revision !== archiveRevision || !TodayCache.snapshot(result, currentDate)) return;
            todayRevision = archiveRevision;
            screenTime.saved(result);
        } else if (result.request_token === queryTokens[task.key]) {
            results = Object.assign({}, results, {[task.key]: result});
        }
    }

    function noteChange(task, result) {
        const overhaul = overhauls.includes(task.request.operation), named = task.key === "catalogUpdate" && result.updated;
        const saved = task.key === "ingest" && result.changed_dates?.length > 0;
        // A routine save of today changes nothing the live report does not know; closed views do no work for it.
        const routine = task.full === false && result.changed_dates?.every(date => date === currentDate);
        if (overhaul || named || saved && !routine) {
            archiveRevision++;
            todayRevision = -1;
            if (overhaul) results = {};
            refreshToday();
            if (overhaul || named) catalogChanged();
            archiveChanged();
            if (!named) snapshotPump.restart();
        } else if (saved) archiveChanged();
        // Names and icons of new apps are looked up with a full import, not after each save of a newly used app.
        if (task.key === "ingest" && task.full && result.new_sources || ["clear", "restore"].includes(task.request.operation)) capture.refresh();
    }

    function finishAction(task, result) {
        const operation = task.request.operation;
        actionMessage = result.path || result.recovery_backup || I18n.trFor(pluginId, "Done");
        if (operation === "clear") lastSync = "";
        if (["clear", "restore"].includes(operation)) {
            activityBatch.observedDate = "";
            if (activitySource.observing) activityBatch.observe(localDate());
            screenTime.archiveReplaced();
            ai.request();
        }
        if (task.request.take_settings) preferences.adopt(result.settings);
        if (operation.startsWith("device_")) {
            keyboard.configure(result.approved, result.approved_pointers);
            devicesChanged();
            keyboardChanged();
            screensChanged();
        }
        if (operation.startsWith("device_") || operation === "pointing_dpi") pointingChanged();
        actionCompleted(operation, result, task.key);
        if (operation === "keyboard_delete") keyboardChanged();
    }

    // ============================================================
    // What others can follow
    // ============================================================
    signal actionCompleted(string operation, var result, string requestToken)
    signal actionFailed(string operation, string message, string requestToken)
    signal archiveChanged()
    signal catalogChanged()
    signal activityChanged()
    signal keyboardChanged()
    signal devicesChanged()
    signal pointingChanged()
    signal screensChanged()
    signal networkChanged()
    signal aiChanged()
    onArchiveChanged: evidence++
    onCatalogChanged: evidence++
    onActivityChanged: evidence++
    onKeyboardChanged: evidence++
    onDevicesChanged: evidence++
    onPointingChanged: evidence++
    onScreensChanged: evidence++
    onNetworkChanged: evidence++
    onAiChanged: evidence++

    // ============================================================
    // Parts
    // ============================================================
    readonly property bool networkObserving: network.observing
    readonly property bool aiImporting: ai.importing
    readonly property string aiImportError: ai.lastError
    function refreshAi() { ai.request(); }

    UI.AiCollector {
        id: ai
        enabledForPlugin: root.initialized
        importerPath: decodeURIComponent(Qt.resolvedUrl("helper/ai_import.py").toString().replace(/^file:\/\//, ""))
        onChanged: root.aiChanged()
    }

    UI.NetworkCollector {
        id: network
        enabledForPlugin: root.initialized
        clientPath: decodeURIComponent(Qt.resolvedUrl("helper/network_client.py").toString().replace(/^file:\/\//, ""))
        onChanged: root.networkChanged()
    }

    UI.ScreenCollector {
        id: screens
        enabledForPlugin: root.initialized && root.keyboardTracking
        intervalSeconds: root.keyboardInterval
        clientPath: decodeURIComponent(Qt.resolvedUrl("helper/screen_client.py").toString().replace(/^file:\/\//, ""))
        onSubmit: (request, key) => root.enqueue(request, key)
        onChanged: root.screensChanged()
        onInventoryChanged: root.devicesChanged()
        onArchiveReady: (request, key) => root.enqueue(request, key)
        onArchiveFailed: (operation, key) => root.actionFailed(operation,
            I18n.trFor(root.pluginId, "Screen activity could not be saved. Try again shortly."), key)
    }

    UI.KeyboardCollector {
        id: keyboard
        intervalSeconds: root.keyboardInterval
        clientPath: decodeURIComponent(Qt.resolvedUrl("helper/keyboard_client.py").toString().replace(/^file:\/\//, ""))
        enabledForPlugin: root.initialized && root.keyboardTracking
        locked: IdleService.isShellLocked || SessionService.locked || SessionService.lockedHint
        onSubmit: (request, key) => root.enqueue(request, key)
        onChanged: root.keyboardChanged()
        onPointerChanged: root.pointingChanged()
        onDevicesExcluded: devices => { if (preferences.exclude(devices)) root.keyboardChanged(); }
        onDeviceSnapshot: request => root.enqueue(request, "deviceObservation:" + (++root.deviceObservationSerial))
        onArchiveReady: (request, key) => screens.archive(request, key)
        onArchiveUnavailable: (operation, key) => root.actionFailed(operation,
            I18n.trFor(root.pluginId, "Keyboard counts could not be saved. Try again shortly."), key)
    }
    Connections {
        target: root
        function onActionCompleted(operation, result, key) { screens.finished(operation, key); keyboard.finished(key); }
        function onActionFailed(operation, message, key) { screens.finished(operation, key); keyboard.finished(key); }
    }

    UI.ActivitySource {
        id: activitySource
        tracking: root.initialized && root.sourceConnected
        onObservingChanged: if (observing) activityBatch.observe(root.localDate())
        onCounted: (metric, appId) => activityBatch.count(metric, appId)
    }
    UI.ActivityBatch {
        id: activityBatch
        dateForEvent: () => root.localDate()
        onWriteReady: helpers.wake()
    }

    UI.HelperQueue {
        id: helpers
        helperPath: root.helperPath
        before: task => root.saveFirst(task)
        whenIdle: () => screenTime.nextTask()
        onAnswered: reply => root.receive(reply)
    }
    UI.CatalogCapture { id: capture; controller: root }
    UI.Preferences { id: preferences; controller: root }
    UI.WindowHost { id: host; controller: root }
    UI.ScreenTimeSync {
        id: screenTime
        enabledForPlugin: root.initialized
        connected: root.sourceConnected
        date: root.currentDate
        firstDay: root.firstDayOfWeek
        turnDay: () => {
            if (!root.updateLocalDate(root.localDate())) return false;
            root.refreshToday();
            return true;
        }
        onWanted: helpers.wake()
        onReported: today => root.publishToday(today)
        onFaulted: message => root.errorMessage = message
    }
    Timer { id: snapshotPump; interval: 200; onTriggered: root.enqueue({operation: "snapshot_work", today: root.currentDate, first_day: root.firstDayOfWeek}, "snapshotWork") }
    Timer {
        interval: 15000
        running: root.initialized
        repeat: true
        onTriggered: if (root.updateLocalDate(root.localDate())) root.refreshToday()
    }
}
