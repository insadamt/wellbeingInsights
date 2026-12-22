// Brings DMS's screen time into the archive and keeps today live between two saves.
//
// DMS keeps a running total per day for 92 days and announces every change of today. Its whole history is imported at the
// start, after a reconnect, after midnight and after the archive was replaced. In between, today is saved at most once per
// `saveEvery`, and its report is composed from the last saved one and the newest announcement. The daemon runs the imports
// in its own queue: it takes them with nextTask() and hands every answer back through answered() or failed().
// Depends on DMS's wellbeing service and ScreenTime.js.
import QtQuick
import qs.Common
import qs.Services
import "ScreenTime.js" as ScreenTime

Item {
    id: root
    visible: false
    property bool enabledForPlugin: false
    property bool connected: false
    property string date: ""
    property int firstDay: 1
    // Moves the daemon to a new day when the clock has; true when it did.
    property var turnDay: () => false
    property int saveEvery: 15 * 60 * 1000
    property int rolloverDelay: 65000

    // ===== What DMS has said =====
    property bool importing: false
    property bool needsHistory: true
    property var historyDays: null
    property var liveSample: null
    // The newest today that is not saved yet, and whether its time to be saved has come.
    property var bufferedToday: null
    property bool todayReady: false
    property var offlinePeak: null
    property string importedSignature: ""
    // Raised by every reset, so an answer to an older question is dropped.
    property int generation: 0
    // Totals around a reset of DMS's counters, replayed in order by the archive.
    property var todayCheckpoints: []
    property var pastCheckpoints: []

    // ===== What the archive has said =====
    property var savedToday: null
    property var liveBasis: null
    property var inFlight: null
    property var retryTask: null

    signal wanted()
    signal reported(var today)
    signal faulted(string message)

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    onConnectedChanged: {
        if (!connected) offlinePeak = bufferedToday;
        reset(true);
        start();
    }
    Connections {
        target: WellbeingService
        function onRevisionChanged() { root.observe(); }
    }

    // ============================================================
    // Reading DMS
    // ============================================================
    function reset(keepToday) {
        generation++;
        answerTimeout.stop();
        historyRetry.stop();
        retryTask = null;
        saveTimer.stop();
        if (!keepToday) {
            todayCheckpoints = [];
            offlinePeak = null;
        }
        importing = false;
        needsHistory = true;
        historyDays = null;
        if (!keepToday) bufferedToday = null;
        todayReady = false;
        importedSignature = "";
    }

    function start() {
        if (!enabledForPlugin || !connected) return;
        turnDay();
        if (!needsHistory || importing || historyDays || rollover.running) return;
        importing = true;
        const asked = generation, day = date;
        answerTimeout.restart();
        DMSService.sendRequest("wellbeing.summary", {days: 92}, response => {
            if (asked !== root.generation) return;
            if (root.turnDay()) return;
            answerTimeout.stop();
            importing = false;
            const days = response?.result?.days;
            const today = Array.isArray(days) ? ScreenTime.daySample(days.find(item => item?.date === day), day) : null;
            if (!today) {
                faulted(tr("Could not read DMS usage history"));
                historyRetry.restart();
                return;
            }
            // If counters reset while disconnected, retain the peak we saw before the disconnect. New notifications
            // received during the request are distinct.
            if (offlinePeak?.day.date === day) {
                if (offlinePeak.day.active > today.day.active)
                    todayCheckpoints = todayCheckpoints.concat([offlinePeak.day, today.day]);
                if (offlinePeak.signature === bufferedToday?.signature) bufferedToday = null;
                offlinePeak = null;
            }
            // Events already buffered can precede this snapshot, which includes the running segment. Do not feed older
            // counters into reset detection.
            if (bufferedToday && bufferedToday.day.active <= today.day.active) {
                if (todayCheckpoints.length) todayCheckpoints = todayCheckpoints.concat([bufferedToday.day]);
                bufferedToday = null;
                todayReady = false;
                saveTimer.stop();
            }
            liveSample = bufferedToday ?? today;
            publish();
            historyDays = {days: days, signature: today.signature};
            if (bufferedToday && !saveTimer.running) saveTimer.start();
            wanted();
        });
    }

    function observe() {
        if (!enabledForPlugin || !connected) return;
        turnDay();
        const sample = ScreenTime.daySample(WellbeingService.today, date);
        if (!sample || sample.signature === liveSample?.signature) return;
        if (!needsHistory && liveSample && liveSample.day.date === date && sample.day.active < liveSample.day.active)
            todayCheckpoints = todayCheckpoints.concat([liveSample.day, sample.day]);
        liveSample = sample;
        bufferedToday = sample;
        display.restart();
        // The first change starts the deadline and later ones do not extend it, so a busy helper cannot drop the newest.
        if (!todayReady && !saveTimer.running) saveTimer.start();
    }

    // DMS can credit the final piece of yesterday on its next minute flush. Both days are read again after that, even
    // when no view is open.
    function dayChanged(previous) {
        if (todayCheckpoints.length && liveSample?.day.date === previous)
            pastCheckpoints = pastCheckpoints.concat(todayCheckpoints, [liveSample.day]);
        liveSample = null;
        liveBasis = null;
        savedToday = null;
        reset();
        rollover.restart();
    }
    // Another archive has taken the place of the one these totals were saved in.
    function archiveReplaced() {
        liveSample = null;
        pastCheckpoints = [];
        liveBasis = null;
        savedToday = null;
        reset();
        start();
    }

    // ============================================================
    // Saving, in the daemon's queue
    // ============================================================
    // Today as it stands now, for something that is about to read the archive; null when it is saved already.
    function flush() {
        if (!bufferedToday || needsHistory) return null;
        todayReady = true;
        return nextTask();
    }

    function nextTask() {
        if (!connected || rollover.running) return null;
        if (retryTask) {
            if (historyRetry.running) return null;
            inFlight = retryTask;
            retryTask = null;
            return inFlight;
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
            saveTimer.stop();
            if (sample.signature === importedSignature && !todayCheckpoints.length) return null;
            days = [sample.day];
            signature = sample.signature;
            checkpoints = todayCheckpoints;
            todayCheckpoints = [];
        } else {
            return null;
        }
        inFlight = {key: "ingest", generation: generation, full: needsHistory, signature: signature,
            request: {operation: "ingest", today: date, first_day: firstDay, days: days, checkpoints: checkpoints, live_counters: true,
                checkpoint_batch: checkpoints.length ? date + ":" + Date.now() + ":" + Math.random() : null}};
        return inFlight;
    }

    function answered(task, result) {
        inFlight = null;
        if (task.generation !== generation) return;
        importedSignature = task.signature;
        needsHistory = false;
        if (task.full) {
            const dates = new Set(task.request.days.map(day => day.date));
            pastCheckpoints = pastCheckpoints.filter(day => !dates.has(day.date));
        }
        if (liveBasis && result.counters) {
            liveBasis = Object.assign({}, liveBasis, {counters: result.counters});
            publish();
        }
    }
    // The exact batch is retried, not newer counters ahead of it. The archive uses the batch's ID to ignore a replay
    // after an interrupted reply.
    function failed(task) {
        inFlight = null;
        if (task.generation !== generation) return;
        retryTask = task;
        if (connected) historyRetry.restart();
    }

    // ============================================================
    // Today, live
    // ============================================================
    function saved(today) {
        savedToday = today;
        liveBasis = today.live_basis ?? null;
        publish();
    }
    function publish() {
        if (!savedToday || savedToday.current.start !== date) return;
        // Checkpoints on their way into the archive count until it has acknowledged them.
        const committing = inFlight ?? retryTask;
        let samples = committing?.generation === generation ? committing.request.checkpoints.concat(committing.request.days).filter(day => day.date === date) : [];
        samples = samples.concat(todayCheckpoints);
        if (liveSample?.day.date === date) samples.push(liveSample.day);
        const nameFor = id => typeof WellbeingService.appName === "function" ? WellbeingService.appName(id) : id;
        reported(ScreenTime.liveReport(savedToday, liveBasis, samples, nameFor));
    }

    Timer { id: rollover; interval: root.rolloverDelay; onTriggered: root.start() }
    Timer { id: historyRetry; interval: 60000; onTriggered: if (root.retryTask) root.wanted(); else root.start() }
    Timer { id: display; interval: 150; onTriggered: root.publish() }
    Timer { id: saveTimer; interval: root.saveEvery; onTriggered: { root.todayReady = !!root.bufferedToday; root.wanted(); } }
    Timer {
        id: answerTimeout
        interval: 15000
        onTriggered: {
            root.generation++;
            root.importing = false;
            root.faulted(root.tr("DMS history request timed out"));
            historyRetry.restart();
        }
    }
}
