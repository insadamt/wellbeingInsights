// Three 50-row pages with generation guards; depends on the daemon's app_list operation.
import QtQuick

Item {
    id: root
    objectName: "wellbeingAppPages"
    property string resultPrefix: "windowPage"
    property bool currentOnly: false
    property var controller: null
    property var selection: ({kind: "day"})
    property var report: null
    property bool live: false
    property string search: ""
    property string generation: ""
    property int serial: 0
    property var pages: ({})
    property var pending: ({})
    property var slots: ({})
    property var order: []
    property int total: 0
    onReportChanged: reset()
    onSearchChanged: debounce.restart()
    onLiveChanged: if (live && report && !pages[0]) requestPage(0)

    function reset() {
        generation = "apps:" + Date.now() + ":" + (++serial) + ":";
        pending = {}; slots = {}; order = []; pages = {};
        total = search || currentOnly ? 0 : report?.apps_total ?? report?.apps?.length ?? 0;
        if (!search && !currentOnly && report) { pages = {0: report.apps ?? []}; order = [0]; }
        else if (report && live) requestPage(0);
    }
    function row(index) { return pages[Math.floor(index / 50)]?.[index % 50] ?? null; }
    function requestRow(index) { if (index >= 0) requestPage(Math.floor(index / 50)); }
    function requestPage(page) {
        if (!live || !controller || !report || pages[page] || pending[page]) return;
        const slot = page % 3;
        const nextPending = Object.assign({}, pending);
        if (slots[slot] !== undefined) delete nextPending[slots[slot]];
        nextPending[page] = true; pending = nextPending;
        slots = Object.assign({}, slots, {[slot]: page});
        controller.requestOperation(Object.assign({}, selection, {operation: "app_list", current_only: currentOnly, search: search, offset: page * 50, limit: 50, request_token: generation + page}), resultPrefix + slot);
    }
    function accept() {
        for (let slot = 0; slot < 3; slot++) {
            const result = controller?.results[resultPrefix + slot];
            if (!result?.request_token?.startsWith(generation)) continue;
            const page = Math.floor(result.offset / 50);
            if (result.request_token !== generation + page || !pending[page]) continue;
            let nextOrder = order.filter(value => value !== page).concat(page);
            const next = Object.assign({}, pages, {[page]: result.apps});
            while (nextOrder.length > 3) delete next[nextOrder.shift()];
            const nextPending = Object.assign({}, pending); delete nextPending[page];
            pending = nextPending; order = nextOrder; total = result.total; pages = next;
        }
    }
    Timer { id: debounce; interval: 150; onTriggered: root.reset() }
    Connections { target: root.controller; function onResultsChanged() { root.accept(); } }
}
