// Keeps display collection alive with the daemon and flushes acknowledged batches before archive actions.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false
    property bool enabledForPlugin: false
    property int intervalSeconds: 60
    property string clientPath
    readonly property bool supported: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    property string session: ""
    property string state: supported ? "awaiting_provider" : "unsupported"
    property string providerState: supported ? "awaiting_provider" : "unsupported"
    property var batch: null
    property bool writing: false
    property var held: []
    property bool paused: false
    property bool stopping: false
    property bool resetAfterAction: false
    signal submit(var request, string key)
    signal archiveReady(var request, string key)
    signal archiveFailed(string operation, string key)
    signal changed()
    signal inventoryChanged()

    onEnabledForPluginChanged: {
        if (enabledForPlugin) start();
        else {
            retry.stop();
            if (transport.running) {
                stopping = true;
                send("barrier");
            }
        }
    }
    onIntervalSecondsChanged: if (session) setInterval()

    function start() {
        if (enabledForPlugin && supported && !held.length && !batch)
            transport.running = true;
    }

    function send(type, sequence) {
        if (transport.running) transport.write(JSON.stringify({type: type, sequence: sequence}) + "\n");
    }

    function setInterval() {
        if (transport.running)
            transport.write(JSON.stringify({type: "set_interval", seconds: intervalSeconds}) + "\n");
    }

    function handle(line) {
        let message;
        try { message = JSON.parse(line); } catch (_) { transport.running = false; return; }
        if (message.type === "hello") {
            session = message.session;
            setInterval();
            if (held.length || stopping) send("barrier");
        } else if (message.type === "status") {
            providerState = message.state;
            state = providerState;
            changed();
            inventoryChanged();
        } else if (message.type === "batch" && !batch && message.session === session) {
            batch = Object.assign({}, message, {operation: "screen_record"});
            save();
        } else if (message.type === "barrier") {
            release();
            if (stopping) {
                stopping = false;
                if (!enabledForPlugin) transport.running = false;
                else if (!held.length) send("resume");
            }
        }
    }

    function save() {
        if (!batch || writing) return;
        writing = true;
        submit(batch, "screenWrite");
    }

    function completed(success, result) {
        writing = false;
        if (success) {
            send("ack", batch.sequence);
            batch = null;
            state = providerState;
            if (result?.changed) changed();
            if (result?.inventory_changed) inventoryChanged();
            if (!transport.running) { release(); start(); }
        } else {
            state = "archive_error";
            retryWrite.restart();
        }
    }

    function archive(request, key) {
        const first = !held.length;
        held = [...held, {request: request, key: key}];
        if (paused || (!transport.running && !batch)) release();
        else if (first) { send("barrier"); barrierTimeout.restart(); }
    }

    function release() {
        if (!held.length) return;
        paused = true;
        barrierTimeout.stop();
        const ready = held.filter(item => !item.forwarded);
        held = held.map(item => Object.assign({}, item, {forwarded: true}));
        ready.forEach(item => archiveReady(item.request, item.key));
    }

    function finished(operation, key) {
        if (!held.some(item => item.key === key)) return;
        resetAfterAction = resetAfterAction || ["clear", "restore", "device_delete"].includes(operation);
        held = held.filter(item => item.key !== key);
        if (held.length) return;
        paused = false;
        if (resetAfterAction && transport.running) transport.running = false;
        else if (transport.running) send("resume");
        else start();
        resetAfterAction = false;
    }

    Timer { id: retry; interval: 5000; onTriggered: root.start() }
    Timer { id: retryWrite; interval: 2000; onTriggered: root.save() }
    Timer {
        id: barrierTimeout
        interval: 35000
        onTriggered: {
            const failed = root.held;
            root.held = [];
            root.transportResume();
            failed.forEach(item => root.archiveFailed(item.request.operation, item.key));
        }
    }

    function transportResume() { if (transport.running) send("resume"); else start(); }

    Process {
        id: transport
        command: ["python3", root.clientPath]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.handle(line) }
        onExited: {
            root.session = "";
            root.providerState = root.supported ? "unavailable" : "unsupported";
            root.state = root.providerState;
            root.stopping = false;
            if (!root.batch) root.release();
            if (root.enabledForPlugin) retry.restart();
            root.changed();
            root.inventoryChanged();
        }
    }
}
