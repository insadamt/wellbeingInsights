// Owns DMS imports and serialized helper calls so every surface shares one archive writer.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import "Format.js" as Format
import "ui/v2_0_0_dev_19/TodayCache.js" as TodayCache
import "ui/v2_0_0_dev_19/ScreenTime.js" as ScreenTime
import "ui/v2_0_0_dev_19" as UI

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
    property int minimumUpdateInterval: 15 * 60 * 1000
    property var liveSample: null
    property var offlinePeak: null
    property var liveBasis: null
    property var savedToday: null
    property var todayCheckpoints: []
    property var pastCheckpoints: []
    property var retrySyncTask: null
    property int helperStarts: 0
    property int rolloverDelay: 65000
    property string importedSignature: ""
    property var pending: []
    property var activeTask: null
    property var localClock: () => new Date()
    property string currentDate: Format.dateKey(new Date())
    property bool windowCreated: false
    property bool windowRequested: false
    property string pendingAppId: ""
    property string pendingPage: ""
    property bool startupSettled: false
    property int archiveRevision: 0
    property int todayRevision: -1
    property var todayWaiters: ({})
    property var queryTokens: ({})
    // The question behind each published report, so a reopened page can show its last answer while it asks again.
    property var answers: ({})
    // Grows with everything recorded or changed, so an answer older than the last growth is known to be stale.
    property int evidence: 0
    property string metric: "screen_time"
    readonly property var todaySnapshot: TodayCache.snapshot(results.today, currentDate)
    readonly property var dashboardSnapshot: metric === "screen_time" ? todaySnapshot
        : results.activityDashboard?.metric === metric ? TodayCache.snapshot(results.activityDashboard, currentDate) : null
    readonly property var independentWindow: wellbeingWindow.item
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
    property var excludedKeyboardDevices: []
    property bool keyboardTracking: true
    property int keyboardInterval: 60
    readonly property string helperPath: decodeURIComponent(Qt.resolvedUrl("helper/main.py").toString().replace(/^file:\/\//, ""))

    onPluginServiceChanged: initialize()
    onPluginIdChanged: initialize()
    onFirstDayOfWeekChanged: if (initialized) snapshotPump.restart()
    Component.onCompleted: initialize()
    onSourceConnectedChanged: {
        if (!sourceConnected) offlinePeak = bufferedToday;
        resetSourceSync(true);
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
        metric = pluginService.loadPluginData?.(pluginId, "metric", "screen_time") ?? "screen_time";
        if (!["screen_time", "openings", "switches"].includes(metric)) metric = "screen_time";
        keyboardTracking = pluginService.loadPluginData?.(pluginId, "keyboardTracking", true) !== false;
        const savedInterval = Number(pluginService.loadPluginData?.(pluginId, "keyboardInterval", 60) ?? 60);
        keyboardInterval = Number.isInteger(savedInterval) && savedInterval >= 1 && savedInterval <= 3600 ? savedInterval : 60;
        const excluded = pluginService.loadPluginData?.(pluginId, "excludedKeyboardDevices", []);
        excludedKeyboardDevices = Array.isArray(excluded) ? excluded : [];
        initialized = true;
        pluginService.setGlobalVar(pluginId, "controller", root);
        refreshToday();
        synchronize();
        capture.refresh();
        snapshotPump.restart();
    }

    function setKeyboardTracking(value) {
        keyboardTracking = value;
        pluginService?.savePluginData?.(pluginId, "keyboardTracking", value);
        screensChanged();
        devicesChanged();
    }

    function setKeyboardInterval(value) {
        if (!Number.isInteger(value) || value < 1 || value > 3600) return;
        keyboardInterval = value;
        pluginService?.savePluginData?.(pluginId, "keyboardInterval", value);
    }

    function excludeKeyboardDevices(devices) {
        if (!Array.isArray(devices)) return;
        const additions = devices.filter(id => typeof id === "string"
            && /^[a-f0-9]{64}$/.test(id) && !excludedKeyboardDevices.includes(id));
        if (!additions.length) return;
        excludedKeyboardDevices = [...excludedKeyboardDevices, ...additions];
        pluginService?.savePluginData?.(pluginId, "excludedKeyboardDevices", excludedKeyboardDevices);
        keyboardChanged();
    }

    function retryKeyboard() { keyboard.retry(); }

    function enableScreenProvider() { screens.enableProvider(); }

    function selectMetric(value) {
        if (value === metric || !["screen_time", "openings", "switches"].includes(value)) return;
        metric = value;
        pluginService?.savePluginData?.(pluginId, "metric", value);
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
        const request = pending[0]?.request;
        const action = request?.operation;
        const archiveAction = ["backup", "restore", "clear"].includes(action);
        const write = activityBatch.nextWrite(archiveAction || ["openings", "switches"].includes(request?.metric));
        if (write) {
            activeTask = {key: "activityWrite", request: write};
        } else if (archiveAction && activityBatch.waitingToRetry) {
            const failed = pending[0];
            pending = pending.slice(1);
            actionFailed(action, I18n.trFor(pluginId, "Activity has not been saved yet. Try again shortly."), failed.key);
            launchNext.restart();
            return;
        } else if (["backup", "export", "app_query"].includes(action) && bufferedToday && !needsHistory) {
            todayReady = true;
            activeTask = nextSyncTask();
        } else {
            activeTask = null;
        }
        if (!activeTask && pending.length) {
            activeTask = pending[0];
            pending = pending.slice(1);
        } else if (!activeTask) {
            activeTask = nextSyncTask();
            if (!activeTask)
                return;
        }
        busy = true;
        taskReplied = false;
        worker.stdinEnabled = true;
        helperStarts++;
        worker.running = true;
        // Whole archives are read and written by these; an old computer or a slow drive needs longer than a report does.
        helperTimeout.interval = ["backup", "backup_check", "restore", "clear"].includes(activeTask.request.operation) ? 600000 : 30000;
        helperTimeout.restart();
    }

    function localDate() { return Format.dateKey(localClock()); }

    function resetSourceSync(preserveToday) {
        sourceGeneration++;
        sourceTimeout.stop();
        historyRetry.stop();
        retrySyncTask = null;
        writeTimer.stop();
        if (!preserveToday) {
            todayCheckpoints = [];
            offlinePeak = null;
        }
        importing = false;
        needsHistory = true;
        historyDays = null;
        if (!preserveToday) bufferedToday = null;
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
            const today = ScreenTime.daySample(days.find(day => day?.date === date), date);
            if (!today) {
                errorMessage = I18n.trFor(pluginId, "Could not read DMS usage history");
                historyRetry.restart();
                return;
            }
            // If counters reset while disconnected, retain the peak we saw before
            // disconnect. New notifications received during the request are distinct.
            if (offlinePeak?.day.date === date) {
                if (offlinePeak.day.active > today.day.active)
                    todayCheckpoints = todayCheckpoints.concat([offlinePeak.day, today.day]);
                if (offlinePeak.signature === bufferedToday?.signature) bufferedToday = null;
                offlinePeak = null;
            }
            // Events already buffered can precede this snapshot, which includes
            // the running segment. Do not feed older counters into reset detection.
            if (bufferedToday && bufferedToday.day.active <= today.day.active) {
                if (todayCheckpoints.length) todayCheckpoints = todayCheckpoints.concat([bufferedToday.day]);
                bufferedToday = null;
                todayReady = false;
                writeTimer.stop();
            }
            liveSample = bufferedToday ?? today;
            publishLiveToday();
            historyDays = {days: days, signature: today.signature};
            if (bufferedToday && !writeTimer.running) writeTimer.start();
            launchNext.restart();
        });
    }

    function observeToday() {
        if (!initialized || !sourceConnected)
            return;
        if (updateLocalDate(localDate())) refreshToday();
        const sample = ScreenTime.daySample(WellbeingService.today, currentDate);
        if (!sample || sample.signature === liveSample?.signature)
            return;
        if (!needsHistory && liveSample && liveSample.day.date === currentDate
                && sample.day.active < liveSample.day.active)
            todayCheckpoints = todayCheckpoints.concat([liveSample.day, sample.day]);
        liveSample = sample;
        bufferedToday = sample;
        liveDisplay.restart();
        // First dirty change starts the write deadline; further changes do not
        // extend it. A busy helper cannot drop the newest counters.
        if (!todayReady && !writeTimer.running) writeTimer.start();
    }

    function nextSyncTask() {
        if (!sourceConnected || rolloverSync.running)
            return null;
        if (retrySyncTask) {
            if (historyRetry.running) return null;
            const retry = retrySyncTask;
            retrySyncTask = null;
            return retry;
        }
        let days, signature, checkpoints = [];
        if (historyDays) {
            days = historyDays.days;
            signature = historyDays.signature;
            historyDays = null;
            const dates = new Set(days.map(day => day.date));
            checkpoints = pastCheckpoints.filter(day => dates.has(day.date)).concat(todayCheckpoints);
            todayCheckpoints = [];
        } else if (!needsHistory && todayReady && bufferedToday) {
            const sample = bufferedToday;
            bufferedToday = null;
            todayReady = false;
            writeTimer.stop();
            if (sample.signature === importedSignature && !todayCheckpoints.length)
                return null;
            days = [sample.day];
            signature = sample.signature;
            checkpoints = todayCheckpoints;
            todayCheckpoints = [];
        } else {
            return null;
        }
        return {key: "ingest", generation: sourceGeneration, full: needsHistory, signature: signature,
            request: {operation: "ingest", today: currentDate, first_day: firstDayOfWeek, days: days,
                checkpoints: checkpoints, live_counters: true,
                checkpoint_batch: checkpoints.length ? currentDate + ":" + Date.now() + ":" + Math.random() : null}};
    }

    function publishLiveToday() {
        if (!savedToday || savedToday.current.start !== currentDate)
            return;
        let samples = [];
        // Include in-flight reset checkpoints until SQLite acknowledges them.
        const committing = (busy && !taskReplied && activeTask?.key === "ingest") ? activeTask : retrySyncTask;
        if (committing?.generation === sourceGeneration)
            samples = committing.request.checkpoints.concat(committing.request.days).filter(day => day.date === currentDate);
        samples = samples.concat(todayCheckpoints);
        if (liveSample?.day.date === currentDate) samples.push(liveSample.day);
        const nameFor = id => typeof WellbeingService.appName === "function" ? WellbeingService.appName(id) : id;
        publishToday(ScreenTime.liveReport(savedToday, liveBasis, samples, nameFor));
    }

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
        enqueue(Object.assign({}, selection, {
            operation: "query", today: date, first_day: firstDayOfWeek
        }), key);
    }

    function updateLocalDate(date) {
        if (date === currentDate) return false;
        if (todayCheckpoints.length && liveSample?.day.date === currentDate)
            pastCheckpoints = pastCheckpoints.concat(todayCheckpoints, [liveSample.day]);
        const next = Object.assign({}, results);
        delete next.today;
        for (const key of Object.keys(todayWaiters)) delete next[key];
        results = next;
        todayWaiters = {};
        liveSample = null;
        liveBasis = null;
        savedToday = null;
        todayRevision = -1;
        pending = pending.filter(task => task.key !== "today");
        currentDate = date;
        if (activitySource.observing) activityBatch.observe(date);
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
                 first_day: firstDayOfWeek, live_basis: true}, "today", archiveRevision);
    }

    function refreshDashboard() {
        if (metric === "screen_time") { refreshToday(); return; }
        updateLocalDate(localDate());
        requestQuery({kind: "day", anchor: currentDate, metric: metric,
                      request_token: metric + ":" + currentDate}, "activityDashboard");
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
        if (["device_catalog", "pointing_query", "screen_query"].includes(request.operation))
            request = Object.assign({}, request, {session: keyboard.session, screen_session: screenSession});
        if (request.operation === "keyboard_query")
            request = Object.assign({}, request, {excluded_devices: excludedKeyboardDevices, session: keyboard.session});
        queryTokens = Object.assign({}, queryTokens, {[key]: request.request_token});
        enqueue(Object.assign({today: localDate(), first_day: firstDayOfWeek}, request), key);
    }

    // Opens on today's overview, on one app, or on a page of the app.
    function openWindow(appId, page) {
        pendingAppId = appId || "";
        pendingPage = page || "";
        PopoutService.closeDankDash();
        if (independentWindow) {
            windowRequested = false;
            independentWindow.showWindow(pendingAppId, pendingPage);
        } else {
            windowRequested = true;
            windowCreated = true;
        }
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
        source: active ? Qt.resolvedUrl("ui/v2_0_0_dev_19/InsightsWindow.qml") : ""
        onLoaded: {
            root.independentWindow.pluginId = root.pluginId;
            root.independentWindow.pluginService = root.pluginService;
            if (root.windowRequested) {
                root.windowRequested = false;
                root.independentWindow.showWindow(root.pendingAppId, root.pendingPage);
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
        function open(): string { root.openWindow(); return "Digital Activity window opened"; }
        function openApp(appId: string): string { root.openWindow(appId); return "App statistics requested"; }
        function openPage(page: string): string { root.openWindow("", page); return "Page requested"; }
        function close(): string { root.closeWindow(); return "Digital Activity window closed"; }
        function toggle(): string {
            if (root.windowRequested || root.independentWindow?.visible) return close();
            return open();
        }
        function status(): string { return root.independentWindow?.visible ? "open" : "closed"; }
        function diagnostics(): string {
            return JSON.stringify({busy: root.busy, operation: root.activeTask?.request.operation,
                pending: root.pending.map(task => task.request.operation), error: root.errorMessage,
                lastSync: root.lastSync, deviceCollectorState: keyboard.state,
                pointingState: root.pointingState, screenState: root.screenState, refreshInterval: root.keyboardInterval,
                helperStarts: root.helperStarts, todayReady: !!root.todaySnapshot,
                windowCreated: root.windowCreated});
        }
    }

    function runAction(operation, path, confirmed, range) {
        actionMessage = "";
        const actionToken = "action:" + (++actionSerial);
        const request = Object.assign({operation: operation, path: path, confirm: confirmed,
                                      today: localDate()}, range || {});
        // The safety copy a restore makes keeps the present settings, like any other backup.
        if (["backup", "restore"].includes(operation)) request.settings = carried.read();
        if (operation === "device_add") {
            request.session = keyboard.session;
            request.screen_session = screenSession;
        }
        if (["backup", "restore", "clear", "keyboard_delete", "device_delete"].includes(operation)) keyboard.archive(request, actionToken);
        else enqueue(request, actionToken);
        return actionToken;
    }

    function receive(reply) {
        taskReplied = true;
        if (activeTask.request.operation === "device_observe") {
            if (reply.ok) {
                if (activeTask.request.session === keyboard.session) keyboard.configure(reply.result.approved, reply.result.approved_pointers);
                devicesChanged();
            } else errorMessage = reply.error;
            return;
        }
        if (activeTask.key === "screenWrite") {
            screens.completed(reply.ok, reply.result);
            return;
        }
        if (["keyboardBegin", "keyboardWrite"].includes(activeTask.key)) {
            keyboard.completed(activeTask, reply.ok, reply.result);
            return;
        }
        if (activeTask.key === "ingest") {
            if (reply.ok && activeTask.generation === sourceGeneration) {
                importedSignature = activeTask.signature;
                needsHistory = false;
                if (activeTask.full) {
                    const dates = new Set(activeTask.request.days.map(day => day.date));
                    pastCheckpoints = pastCheckpoints.filter(day => !dates.has(day.date));
                }
                if (liveBasis && reply.result.counters) {
                    liveBasis = Object.assign({}, liveBasis, {counters: reply.result.counters});
                    publishLiveToday();
                }
            } else if (!reply.ok) {
                retryIngest();
            }
        }
        helperTimeout.stop();
        if (activeTask.key === "activityWrite") {
            if (reply.ok) {
                activityBatch.acknowledged();
                if (reply.result.new_sources || reply.result.duplicate) { capture.refresh(); catalogChanged(); }
                if (reply.result.changed_dates?.length) activityChanged();
            } else {
                activityBatch.failed();
            }
        }
        if (!reply.ok) {
            // A wrong file or a missing report is told where it was asked for, not in the shared archive error line.
            if (["network_query", "backup_check"].includes(activeTask.request.operation)) {
                actionFailed(activeTask.request.operation, reply.error || I18n.trFor(pluginId, "Network report unavailable"), activeTask.request.request_token);
                return;
            }
            // AI Activity errors belong to the AI page, not the shared archive error line.
            if (activeTask.request.operation.startsWith("ai_")) {
                actionFailed(activeTask.request.operation, reply.error || I18n.trFor(pluginId, "AI Activity report unavailable"),
                             activeTask.key.startsWith("action:") ? activeTask.key : activeTask.request.request_token);
                return;
            }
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
        if (["query", "app_query", "app_list", "catalog_list", "suggestions", "merge_preview", "merged_groups", "keyboard_query", "pointing_catalog", "pointing_query", "screen_query", "overview_query", "device_catalog", "network_query", "ai_query", "ai_accounts", "status", "backup_check"].includes(activeTask.request.operation)) {
            if (result.last_sync) lastSync = result.last_sync;
            if (activeTask.key === "today") {
                startupSettled = true;
                if (activeTask.revision === archiveRevision && TodayCache.snapshot(result, currentDate)) {
                    todayRevision = archiveRevision;
                    savedToday = result;
                    liveBasis = result.live_basis ?? null;
                    publishLiveToday();
                }
            } else if (result.request_token === queryTokens[activeTask.key]) {
                const next = Object.assign({}, results);
                next[activeTask.key] = result;
                results = next;
            }
        }
        const mutated = activeTask.key === "ingest" ? result.changed_dates?.length > 0 : ["clear", "restore", "merge", "undo_merge", "update_group", "remove_group_member"].includes(activeTask.request.operation);
        const routineToday = activeTask.key === "ingest" && activeTask.full === false
            && result.changed_dates?.every(date => date === currentDate);
        if (mutated && !routineToday) {
            archiveRevision++;
            todayRevision = -1;
            if (["clear", "restore", "merge", "undo_merge", "update_group", "remove_group_member"].includes(activeTask.request.operation)) { results = {}; catalogChanged(); }
            refreshToday();
            archiveChanged();
            snapshotPump.restart();
        } else if (mutated) {
            // Active historical views may refresh; closed views do no work.
            archiveChanged();
        }
        // Discover names/icons with the next full catch-up or catalog opening,
        // not after each incremental write for a newly used app.
        if ((activeTask.key === "ingest" && activeTask.full && result.new_sources) || ["clear", "restore"].includes(activeTask.request.operation))
            capture.refresh();
        if (activeTask.key.startsWith("action:")) {
            actionMessage = result.path || result.recovery_backup || I18n.trFor(pluginId, "Done");
            if (activeTask.request.operation === "clear")
                lastSync = "";
            if (["clear", "restore"].includes(activeTask.request.operation)) {
                activityBatch.observedDate = "";
                if (activitySource.observing) activityBatch.observe(localDate());
            }
            if (["clear", "restore"].includes(activeTask.request.operation)) {
                liveSample = null;
                pastCheckpoints = [];
                liveBasis = null;
                savedToday = null;
                resetSourceSync();
                synchronize();
                ai.request();
            }
            if (activeTask.request.take_settings) carried.apply(result.settings);
            if (activeTask.request.operation.startsWith("device_")) {
                keyboard.configure(result.approved, result.approved_pointers);
                devicesChanged();
                keyboardChanged();
                pointingChanged();
                screensChanged();
            }
            if (activeTask.request.operation === "pointing_dpi") pointingChanged();
            actionCompleted(activeTask.request.operation, result, activeTask.key);
            if (activeTask.request.operation === "keyboard_delete") keyboardChanged();
        }
    }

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
        onDevicesExcluded: devices => root.excludeKeyboardDevices(devices)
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
        onWriteReady: launchNext.restart()
    }

    UI.CatalogCapture { id: capture; controller: root }
    UI.CarriedSettings { id: carried; controller: root }
    Timer { id: snapshotPump; interval: 200; onTriggered: root.enqueue({operation: "snapshot_work", today: root.currentDate, first_day: root.firstDayOfWeek}, "snapshotWork") }
    Timer { id: launchNext; interval: 0; onTriggered: root.runNext() }
    function retryIngest() {
        if (activeTask?.key !== "ingest" || activeTask.generation !== sourceGeneration)
            return;
        // Retry this exact batch, not newer counters ahead of it. SQLite uses the
        // checkpoint batch ID to ignore a replay after an interrupted reply.
        retrySyncTask = activeTask;
        if (sourceConnected) historyRetry.restart();
    }

    Timer {
        interval: 15000
        running: root.initialized
        repeat: true
        onTriggered: if (root.updateLocalDate(root.localDate())) root.refreshToday()
    }
    Timer { id: rolloverSync; interval: root.rolloverDelay; onTriggered: root.synchronize() }
    Timer { id: historyRetry; interval: 60000; onTriggered: if (root.retrySyncTask) launchNext.restart(); else root.synchronize() }
    Timer { id: liveDisplay; interval: 150; onTriggered: root.publishLiveToday() }
    Timer {
        id: writeTimer
        interval: root.minimumUpdateInterval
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
            if (!root.taskReplied) {
                root.retryIngest();
                if (root.activeTask?.key === "activityWrite") activityBatch.failed();
                if (["keyboardBegin", "keyboardWrite"].includes(root.activeTask?.key))
                    keyboard.completed(root.activeTask, false, null);
                if (root.activeTask?.key === "screenWrite") screens.completed(false, null);
            }
            if (!root.taskReplied && ["network_query", "backup_check"].includes(root.activeTask?.request.operation))
                root.actionFailed(root.activeTask.request.operation, root.errorMessage || I18n.trFor(root.pluginId, "Network report unavailable"), root.activeTask.request.request_token);
            if (!root.taskReplied && ["ai_query", "ai_accounts"].includes(root.activeTask?.request.operation))
                root.actionFailed(root.activeTask.request.operation, I18n.trFor(root.pluginId, "AI Activity report unavailable"), root.activeTask.request.request_token);
            if (!root.taskReplied && root.activeTask?.key.startsWith("action:"))
                root.actionFailed(root.activeTask.request.operation, root.errorMessage || I18n.trFor(root.pluginId, "Archive operation failed"), root.activeTask.key);
            if (root.activeTask?.key === "today") root.startupSettled = true;
            root.busy = false;
            launchNext.restart();
        }
    }
}
