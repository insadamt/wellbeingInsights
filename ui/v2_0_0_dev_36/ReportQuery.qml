// One guarded report request. Changing the request asks again; the last answer stays on screen until the new one
// arrives, and an answer to an older question is dropped. A page opened again starts with the answer its question got
// last time, so it never starts empty. Depends on the daemon's request functions, results and answers.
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
    // An answer stands this long while no source has recorded anything since; zero always asks again.
    property int keeps: 0
    property var report: null
    // The request `report` answers. Headings and legends read the period from here, so a figure never stands under the
    // name of a period that was chosen but has not arrived yet.
    property var answered: null
    property bool loading: false
    property string error: ""
    property string token: ""
    property int serial: 0
    property bool queued: false
    property var asked: null
    // The daemon adds what a running period is compared with, so another choice there makes it another question.
    readonly property string question: request ? (controller?.compareWith ?? "") + JSON.stringify(request) : ""

    onQuestionChanged: Qt.callLater(ask)
    onLiveChanged: if (live) Qt.callLater(ask)
    onControllerChanged: Qt.callLater(ask)

    function ask(again) {
        if (!live || !controller || !request) return;
        recall();
        if (!again && stands()) { token = ""; loading = false; error = ""; return; }
        token = key + ":" + Date.now() + ":" + (++serial);
        asked = {question: question, request: request, evidence: controller.evidence, time: Date.now()};
        loading = true;
        const next = Object.assign({}, request, {request_token: token});
        if (entry === "query") controller.requestQuery(next, key);
        else if (entry === "app") controller.requestAppQuery(request.app_id, next, key);
        else controller.requestOperation(next, key);
    }
    function stands() {
        const last = controller.answers?.[key];
        return keeps > 0 && report !== null && last?.report === report && last.question === question
            && last.evidence === controller.evidence && Math.abs(Date.now() - last.time) < keeps;
    }
    // Emptying the archive empties the daemon's results, and with them every answer kept here.
    function recall() {
        const last = controller.answers?.[key];
        if (report !== null || last?.question !== question || controller.results?.[key] !== last.report) return;
        answered = request;
        report = last.report;
    }
    // Background refresh; the pace keeps a busy source from starting a helper every second.
    function refresh() {
        if (!live) return;
        if (pacing.running) { queued = true; return; }
        ask(true);
        if (pace > 0) pacing.restart();
    }
    // Takes an answer that came another way, such as the list a saved change returns, and drops any older one on its way.
    function accept(result) { token = ""; loading = false; error = ""; report = result; }
    function clear() { report = null; answered = null; token = ""; loading = false; error = ""; }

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
            root.answered = root.asked.request;
            root.report = next;
            if (root.controller.answers) root.controller.answers[root.key] = {question: root.asked.question, report: next, evidence: root.asked.evidence, time: root.asked.time};
        }
        function onActionFailed(operation, message, failed) {
            if (failed !== "" && failed === root.token) { root.loading = false; root.error = message; }
        }
        function onErrorMessageChanged() {
            if (root.loading && root.controller.errorMessage) { root.loading = false; root.error = root.controller.errorMessage; }
        }
    }
}
