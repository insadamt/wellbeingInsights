// One guarded report request. Changing the request asks again; the last answer stays on screen until the new one
// arrives, and an answer to an older question is dropped. Depends on the daemon's request functions and results.
import QtQuick

Item {
    id: root
    visible: false
    property var controller: null
    property bool live: false
    // Slot in the daemon's results; requests that share a slot replace each other.
    property string key: ""
    // The complete question without its token; null pauses the query.
    property var request: null
    // Screen time and app reports have their own entry points: "query" and "app".
    property string entry: "operation"
    // Shortest time between background refreshes, for sources that change every second.
    property int pace: 0
    property var report: null
    property bool loading: false
    property string error: ""
    property string token: ""
    property int serial: 0
    property bool queued: false
    readonly property string question: request ? JSON.stringify(request) : ""

    onQuestionChanged: Qt.callLater(ask)
    onLiveChanged: if (live) Qt.callLater(ask)
    onControllerChanged: Qt.callLater(ask)

    function ask() {
        if (!live || !controller || !request) return;
        token = key + ":" + Date.now() + ":" + (++serial);
        loading = true;
        const next = Object.assign({}, request, {request_token: token});
        if (entry === "query") controller.requestQuery(next, key);
        else if (entry === "app") controller.requestAppQuery(request.app_id, next, key);
        else controller.requestOperation(next, key);
    }
    // Background refresh; the pace keeps a busy source from starting a helper every second.
    function refresh() {
        if (!live) return;
        if (pacing.running) { queued = true; return; }
        ask();
        if (pace > 0) pacing.restart();
    }
    // Takes an answer that came another way, such as the list a saved change returns, and drops any older one on its way.
    function accept(result) { token = ""; loading = false; error = ""; report = result; }
    function clear() { report = null; token = ""; loading = false; error = ""; }

    Timer {
        id: pacing
        interval: root.pace
        onTriggered: if (root.queued) { root.queued = false; root.refresh(); }
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onResultsChanged() {
            const next = root.controller.results?.[root.key];
            if (!root.token || next?.request_token !== root.token || next === root.report) return;
            root.error = "";
            root.loading = false;
            root.report = next;
        }
        function onActionFailed(operation, message, failed) {
            if (failed !== "" && failed === root.token) { root.loading = false; root.error = message; }
        }
        function onErrorMessageChanged() {
            if (root.loading && root.controller.errorMessage) { root.loading = false; root.error = root.controller.errorMessage; }
        }
    }
}
