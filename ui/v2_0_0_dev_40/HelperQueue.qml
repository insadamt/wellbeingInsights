// Runs the helper's calls one at a time, in the order they were asked for, and hands back every answer. A helper is one
// short Python process per request: it reads the request from its input and prints one JSON object. A helper that dies,
// hangs or prints anything else counts as a refused request, so its caller has one place for failures. Depends on python3.
import QtQuick
import Quickshell.Io
import qs.Common

Item {
    id: root
    visible: false
    property string helperPath: ""
    // {key, request, …}; everything a caller adds comes back with the answer.
    property var pending: []
    property var active: null
    property bool busy: false
    property int starts: 0
    // What has to run before the next task, such as counts it is about to read: a task, or null for nothing. False drops
    // the waiting task, which has then been told why.
    property var before: task => null
    // Asked when nothing waits, for work that can always wait its turn.
    property var whenIdle: () => null
    readonly property var background: ["snapshot_work", "catalog_sources", "catalog_update"]
    // Milliseconds a helper may take. Whole archives take an old computer or a slow drive longer than any report.
    property int patience: 30000
    property int longPatience: 600000
    readonly property var lengthy: ["backup", "backup_check", "restore", "clear"]
    property bool replied: false
    property bool late: false
    signal answered(var reply)

    // A newer task of the same key replaces the waiting one, so quick changes of a filter ask once.
    function enqueue(task) {
        const tasks = pending.filter(item => item.key !== task.key);
        const waits = item => background.includes(item.request.operation);
        const index = waits(task) ? tasks.length : tasks.findIndex(waits);
        tasks.splice(index < 0 ? tasks.length : index, 0, task);
        pending = tasks;
        wake();
    }
    function wake() { launch.restart(); }

    function next() {
        if (busy) return;
        const waiting = pending[0], first = before(waiting);
        if (first === false) {
            pending = pending.filter(task => task !== waiting);
            wake();
            return;
        }
        const task = first ?? waiting ?? whenIdle();
        if (!task) return;
        if (task === waiting) pending = pending.slice(1);
        active = task;
        busy = true;
        replied = false;
        late = false;
        starts++;
        worker.stdinEnabled = true;
        worker.running = true;
        limit.interval = lengthy.includes(task.request.operation) ? longPatience : patience;
        limit.restart();
    }

    function finish(reply) {
        if (replied) return;
        replied = true;
        limit.stop();
        answered(reply);
    }

    Timer { id: launch; interval: 0; onTriggered: root.next() }
    Timer { id: limit; onTriggered: { root.late = true; worker.running = false; } }
    Process {
        id: worker
        command: ["python3", root.helperPath]
        onStarted: {
            write(JSON.stringify(root.active.request));
            stdinEnabled = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let reply = null;
                try { reply = JSON.parse(text); } catch (_) {}
                if (reply) root.finish(reply);
            }
        }
        stderr: StdioCollector {}
        onExited: {
            root.finish({ok: false, error: root.late ? I18n.trFor("wellbeingInsights", "Archive operation timed out") : I18n.trFor("wellbeingInsights", "Python helper could not complete the operation")});
            root.busy = false;
            root.wake();
        }
    }
}
