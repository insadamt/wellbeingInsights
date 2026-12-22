// The helper queue on its own: order, replaced and background tasks, what goes first, and helpers that never answer.
import QtQuick
import Quickshell
import "PLUGIN_DIRECTORY/ui/v2_0_0_dev_19" as UI

ShellRoot {
    id: root
    property var log: []
    property var dropped: []
    property bool prepared: false
    property bool idled: false
    readonly property var wanted: [
        ["first", "one"], ["filter", "newest"], ["refused", "refused"], ["dies", "Python helper could not complete the operation"],
        ["babbles", "Python helper could not complete the operation"], ["hangs", "Archive operation timed out"],
        ["prepares", "saved first"], ["reads", "after saving"], ["background", "last"], ["idle", "whenever"]]

    UI.HelperQueue {
        id: queue
        helperPath: decodeURIComponent(Qt.resolvedUrl("PLUGIN_DIRECTORY/helper/queue_helper.py").toString().replace(/^file:\/\//, ""))
        patience: 700
        before: task => {
            if (task?.key === "impossible") { root.dropped = root.dropped.concat(task.key); return false; }
            if (task?.key !== "reads" || root.prepared) return null;
            root.prepared = true;
            return {key: "prepares", request: {operation: "ask", say: "saved first"}};
        }
        whenIdle: () => {
            if (root.idled) return null;
            root.idled = true;
            return {key: "idle", request: {operation: "ask", say: "whenever"}};
        }
        onAnswered: reply => root.log = root.log.concat([[queue.active.key, reply.ok ? reply.result : reply.error]])
    }
    Component.onCompleted: {
        queue.enqueue({key: "first", request: {operation: "ask", say: "one"}});
        queue.enqueue({key: "background", request: {operation: "snapshot_work", say: "last"}});
        queue.enqueue({key: "filter", request: {operation: "ask", say: "older"}});
        queue.enqueue({key: "filter", request: {operation: "ask", say: "newest"}});
        queue.enqueue({key: "refused", request: {operation: "ask", ok: false}});
        queue.enqueue({key: "dies", request: {operation: "die"}});
        queue.enqueue({key: "babbles", request: {operation: "babble"}});
        queue.enqueue({key: "hangs", request: {operation: "hang"}});
        queue.enqueue({key: "impossible", request: {operation: "ask"}});
        queue.enqueue({key: "reads", request: {operation: "ask", say: "after saving"}});
    }
    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            if (root.log.length < root.wanted.length || queue.busy) return;
            const right = JSON.stringify(root.log) === JSON.stringify(root.wanted) && JSON.stringify(root.dropped) === "[\"impossible\"]" && queue.pending.length === 0;
            console[right ? "warn" : "error"](right ? "QUEUE_PASS" : "QUEUE_FAIL " + JSON.stringify(root.log) + " dropped " + root.dropped);
            Qt.exit(right ? 0 : 1);
        }
    }
    Timer { interval: 15000; running: true; onTriggered: { console.error("QUEUE_TIMEOUT", JSON.stringify(root.log)); Qt.exit(1); } }
}
