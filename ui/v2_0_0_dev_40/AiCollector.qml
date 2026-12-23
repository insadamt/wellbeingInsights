// Runs the low-priority AI Activity importer shortly after start, every five minutes and on request.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    id: root
    visible: false
    property bool enabledForPlugin: false
    property string importerPath
    property int periodMs: 5 * 60 * 1000
    property int minimumGapMs: 30 * 1000
    property double lastStarted: 0
    property bool requestedAgain: false
    property bool changedFiles: false
    property string lastError: ""
    readonly property bool importing: process.running
    signal changed()

    onEnabledForPluginChanged: {
        if (enabledForPlugin) firstRun.restart();
        else { firstRun.stop(); deferred.stop(); }
    }

    // Visible AI pages ask for fresh data; requests closer than the minimum gap run once afterwards.
    function request() {
        if (!enabledForPlugin) return;
        if (process.running) { requestedAgain = true; return; }
        const wait = lastStarted + minimumGapMs - Date.now();
        if (wait > 0) { deferred.interval = wait; deferred.restart(); return; }
        start();
    }
    function start() {
        lastStarted = Date.now();
        changedFiles = false;
        process.running = true;
    }

    Timer { id: firstRun; interval: 5000; onTriggered: root.start() }
    Timer { id: deferred; onTriggered: root.request() }
    Timer { interval: root.periodMs; running: root.enabledForPlugin; repeat: true; onTriggered: root.request() }

    Process {
        id: process
        command: ["python3", root.importerPath]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const result = JSON.parse(line);
                    if (result.changed_files > 0) root.changedFiles = true;
                } catch (error) {}
            }
        }
        stderr: StdioCollector { id: errors }
        onExited: exitCode => {
            root.lastError = exitCode === 0 ? "" : (errors.text.trim().split("\n").pop() || "AI import failed");
            if (root.changedFiles) root.changed();
            if (root.requestedAgain) { root.requestedAgain = false; root.request(); }
        }
    }
}
