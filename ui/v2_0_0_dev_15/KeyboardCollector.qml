// Owns the input collector lease, pointing snapshots, and keyboard archive barriers.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    id: root
    visible: false
    property int intervalSeconds: 60
    property string clientPath
    property bool enabledForPlugin: false
    property bool locked: false
    property string state: enabledForPlugin ? "connecting" : "disabled"
    property string collectorState: ""
    property var connected: []
    property var pointing: null
    property bool pointingSupported: true
    property bool pointingMetrics: false
    property var pointingReaders: []
    readonly property string pointingState: pointing !== null ? "ready"
        : !enabledForPlugin ? "disabled" : locked ? "suspended"
        : !pointingSupported ? "incompatible"
        : ["tracking", "no_keyboard"].includes(state) ? "unavailable" : state
    property string session: ""
    property int observationSequence: 0
    property var approvedSources: null
    signal deviceSnapshot(var request)
    function observeDevices(connections, observedAt) {
        if (!session) return;
        deviceSnapshot({operation: "device_observe", session: session,
            sequence: ++observationSequence, observed_at: observedAt || new Date().toISOString(),
            connections: connections});
    }
    function configure(sources, pointers) {
        const command = {type: "configure", sources: sources};
        if (pointingMetrics) command.pointer_sources = pointers ?? [];
        if (!session || JSON.stringify(command) === JSON.stringify(approvedSources)) return;
        approvedSources = command;
        transport.write(JSON.stringify(command) + "\n");
    }
    property bool registered: false
    property var batch: null
    property int lastSequence: 0
    property bool writing: false
    property var archiveQueue: []
    property string archiveKey: ""
    property bool waitingBarrier: false
    signal submit(var request, string key)
    signal archiveReady(var request, string key)
    signal archiveUnavailable(string operation, string key)
    signal changed()
    signal pointerChanged()
    signal devicesExcluded(var devices)
    signal pointingObserved(var devices)

    onIntervalSecondsChanged: {
        if (session && transport.running)
            transport.write(JSON.stringify({type: "set_interval", seconds: intervalSeconds}) + "\n");
    }
    onEnabledForPluginChanged: {
        if (enabledForPlugin) start();
        else {
            restart.stop();
            transport.running = false;
            state = "disabled";
            pointing = null;
        }
    }
    onLockedChanged: {
        if (locked) {
            pointing = null;
            observeDevices(null);
            send("suspend");
        } else if (archiveKey === "") {
            if (transport.running && session) send("resume");
            else start();
        }
    }

    function start() {
        if (!enabledForPlugin || locked || archiveKey || transport.running || writing || batch) return;
        state = "connecting";
        transport.running = true;
    }
    function retry() {
        restart.stop();
        start();
    }
    function send(type, sequence) {
        if (!transport.running || !session) return;
        const command = sequence === undefined ? {type: type} : {type: type, sequence: sequence};
        transport.write(JSON.stringify(command) + "\n");
    }
    function handle(line) {
        let message;
        try { message = JSON.parse(line); } catch (_) { transport.running = false; return; }
        if (message.type === "status") {
            collectorState = message.state;
            if (session) observeDevices(enabledForPlugin && !locked ? message.connections ?? null : null, message.observed_at);
            if (enabledForPlugin && state !== "archive_error") state = collectorState;
            connected = message.connected ?? [];
            pointingReaders = message.pointing_readers ?? [];
            if (session && enabledForPlugin && !locked) {
                pointingSupported = message.pointing !== undefined;
                const devices = Array.isArray(message.pointing) ? message.pointing : null;
                if (JSON.stringify(devices) !== JSON.stringify(pointing)) {
                    pointing = devices;
                    if (devices?.length) pointingObserved(devices);
                }
            }
            if (session && message.excluded?.length) devicesExcluded(message.excluded);
        } else if (message.type === "hello" && message.version === 4) {
            if (!transport.running || (archiveKey && !waitingBarrier)) return;
            pointingMetrics = message.pointing_metrics === true;
            session = message.session;
            observationSequence = 0;
            approvedSources = null;
            transport.write(JSON.stringify({type: "set_interval", seconds: intervalSeconds}) + "\n");
            lastSequence = 0;
            writing = true;
            submit({operation: "keyboard_begin", session: session}, "keyboardBegin");
            if (!enabledForPlugin || locked) send("suspend");
            if (waitingBarrier) send("barrier");
        } else if (message.type === "batch" && session) {
            if (message.sequence <= lastSequence) {
                send("ack", message.sequence);
                return;
            }
            if (batch) return;
            batch = {operation: "keyboard_record", session: session,
                     sequence: message.sequence, devices: message.devices, pointing: message.pointing ?? []};
            save();
        } else if (message.type === "barrier" && waitingBarrier) {
            releaseArchive();
        }
    }
    function save() {
        if (!registered || writing || !batch) return;
        writing = true;
        submit(batch, "keyboardWrite");
    }
    function completed(task, success, result) {
        const request = task.request;
        writing = false;
        if (task.key === "keyboardBegin") {
            registered = success;
            if (!success) {
                batch = null;
                state = "archive_error";
                transport.running = false;
            } else {
                save();
            }
        } else if (success) {
            batch = null;
            retryWrite.stop();
            lastSequence = request.sequence;
            if (request.session === session) send("ack", request.sequence);
            if (enabledForPlugin && transport.running && collectorState) state = collectorState;
            if (result?.changed) changed();
            if (result?.pointing_changed) pointerChanged();
        } else if (batch) {
            state = "archive_error";
            retryWrite.restart();
        }
        if (!transport.running && !writing && !batch) {
            if (waitingBarrier) releaseArchive();
            else if (enabledForPlugin) restart.restart();
        }
    }
    function archive(request, key) {
        archiveQueue = [...archiveQueue, {request: request, key: key}];
        if (!archiveKey) nextArchive();
    }
    function nextArchive() {
        if (archiveQueue.length === 0) {
            archiveKey = "";
            if (session && enabledForPlugin && !locked) send("resume");
            else start();
            return;
        }
        archiveKey = archiveQueue[0].key;
        waitingBarrier = true;
        if (transport.running && session) send("barrier");
        if (!writing && !batch && !session) {
            transport.running = false;
            releaseArchive();
        } else {
            barrierTimeout.restart();
        }
    }
    function releaseArchive() {
        waitingBarrier = false;
        barrierTimeout.stop();
        const item = archiveQueue[0];
        archiveQueue = archiveQueue.slice(1);
        if (["clear", "restore", "keyboard_delete", "device_delete"].includes(item.request.operation)) {
            // Retire the session so its queued data cannot restore deleted history.
            session = "";
            pointing = null;
            registered = false;
            transport.running = false;
        }
        archiveReady(item.request, item.key);
    }
    function finished(key) {
        if (key !== archiveKey || waitingBarrier) return;
        nextArchive();
    }

    Timer {
        id: restart
        interval: 30000
        onTriggered: root.start()
    }
    Timer {
        id: retryWrite
        interval: 2000
        onTriggered: root.save()
    }
    Timer {
        id: barrierTimeout
        interval: root.intervalSeconds * 1000 + 35000
        onTriggered: {
            const item = root.archiveQueue[0];
            root.archiveQueue = root.archiveQueue.slice(1);
            root.waitingBarrier = false;
            root.archiveUnavailable(item.request.operation, item.key);
        }
    }
    Process {
        id: transport
        command: ["python3", root.clientPath]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.handle(line) }
        onExited: {
            root.observeDevices(null);
            root.approvedSources = null;
            root.connected = [];
            root.pointing = null;
            root.pointingSupported = true;
            root.pointingMetrics = false;
            root.pointingReaders = [];
            root.session = "";
            root.collectorState = "";
            if (!root.writing && !root.batch) {
                root.registered = false;
                if (root.waitingBarrier) root.releaseArchive();
            }
            if (root.enabledForPlugin) {
                if (["connecting", "tracking", "suspended", "no_keyboard"].includes(root.state))
                    root.state = root.locked ? "suspended" : "unavailable";
                restart.restart();
            }
        }
    }
}
