// Batches compositor counters for the daemon's serialized helper and retains unacknowledged writes for retry.
import QtQml

QtObject {
    id: root
    required property var dateForEvent
    property int flushDelay: 2000
    property var pendingDays: new Map()
    property var inFlight: null
    property int serial: 0
    property string session: Date.now().toString(36) + ":" + Math.random().toString(36).slice(2)
    property string observedDate: ""
    readonly property bool waitingToRetry: retry.running
    signal writeReady()

    function observe(date) {
        if (date === observedDate) return;
        observedDate = date;
        day(date);
    }

    function day(date) {
        if (!pendingDays.has(date)) {
            pendingDays.set(date, Object.create(null));
            if (!flush.running && !retry.running) flush.start();
        }
        return pendingDays.get(date);
    }

    function count(metric, appId) {
        const date = dateForEvent();
        observe(date);
        const apps = day(date);
        const counters = apps[appId] ?? {openings: 0, switches: 0};
        counters[metric]++;
        apps[appId] = counters;
    }

    function nextWrite(force) {
        if (retry.running || (!force && flush.running)) return null;
        if (inFlight) return inFlight;
        if (!pendingDays.size) return null;
        flush.stop();
        const activity = [];
        for (const [date, apps] of pendingDays) activity.push({date, apps});
        pendingDays.clear();
        inFlight = {operation: "record_activity", session: session, sequence: ++serial, activity};
        return inFlight;
    }

    function acknowledged() { inFlight = null; }
    function failed() { if (inFlight) retry.restart(); }

    property Timer flush: Timer { interval: root.flushDelay; onTriggered: root.writeReady() }
    property Timer retry: Timer { interval: 15000; onTriggered: root.writeReady() }
}
