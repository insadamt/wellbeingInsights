// Three 50-row pages with generation guards; depends on the daemon's app_list operation.
import QtQuick
import "AppSearch.js" as Search

Item {
    id: root
    objectName: "wellbeingAppPages"
    property string resultPrefix: "windowPage"
    property bool currentOnly: false
    // True when the report's own rows are already limited to apps used in the period.
    property bool reportFiltered: false
    readonly property bool ownRows: !currentOnly || reportFiltered
    property string sort: "most"
    property var controller: null
    property var selection: ({kind: "day"})
    property var report: null
    property bool live: false
    property string search: ""
    readonly property string searchKey: Search.normalize(search)
    property string appliedSearch: ""
    property bool searchFailed: false
    readonly property bool searching: !searchFailed && (searchKey !== appliedSearch || (!!searchKey && !!pending[0] && !pages[0]))
    property string generation: ""
    property int serial: 0
    property var pages: ({})
    property var dirtyPages: ({})
    property string contextKey: ""
    property var pending: ({})
    property var slots: ({})
    property var order: []
    property int total: 0
    onReportChanged: refreshReport()
    onSortChanged: reset()
    onSearchKeyChanged: {
        searchFailed = false;
        if (report?.today_apps || !searchKey) reset();
        else debounce.restart();
    }
    onLiveChanged: {
        if (!live || !report || report.today_apps) return;
        if (!pages[0]) requestPage(0);
        for (const page of Object.keys(dirtyPages)) requestPage(Number(page));
    }

    function reportContext() {
        return JSON.stringify([report?.metric, report?.period, report?.current?.start, report?.current?.end, searchKey, currentOnly]);
    }
    function refreshReport() {
        if (report?.today_apps || contextKey.endsWith(":live")) { reset(); return; }
        if (!report || reportContext() !== contextKey) { reset(); return; }
        generation = "apps:" + Date.now() + ":" + (++serial) + ":";
        pending = {}; slots = {};
        const dirty = {};
        for (const page of Object.keys(pages)) dirty[page] = true;
        dirtyPages = dirty;
        // Keep visible rows while refreshing their pages so the list model never collapses to zero.
        if (!appliedSearch && ownRows) {
            total = report.apps_total ?? report.apps?.length ?? 0;
            const next = Object.assign({}, pages);
            if (next[0]) { next[0] = report.apps ?? []; delete dirtyPages[0]; }
            pages = next;
        } else pages = Object.assign({}, pages);
        if (live && (!ownRows || appliedSearch) && !pages[0]) requestPage(0);
    }
    function reset() {
        debounce.stop();
        appliedSearch = searchKey;
        searchFailed = false;
        contextKey = reportContext() + (report?.today_apps ? ":live" : "");
        dirtyPages = {};
        generation = "apps:" + Date.now() + ":" + (++serial) + ":";
        pending = {}; slots = {}; order = []; pages = {};
        if (report?.today_apps) {
            total = localRows().length;
            return;
        }
        total = appliedSearch || !ownRows ? 0 : report?.apps_total ?? report?.apps?.length ?? 0;
        if (!appliedSearch && ownRows && report) { pages = {0: report.apps ?? []}; order = [0]; }
        else if (report && live) requestPage(0);
    }
    readonly property var liveRows: report?.today_apps ? localRows() : null
    readonly property var loaded: liveRows ?? [].concat(...Object.values(pages))
    function localRows() {
        const terms = searchKey ? searchKey.split(" ") : [];
        const rows = (report?.today_apps ?? []).filter(app => (!currentOnly || app.seconds > 0)
            && Search.matches(app, terms));
        if (sort === "name") rows.sort((a, b) => (a.name || a.id).localeCompare(b.name || b.id));
        else if (sort === "least") rows.sort((a, b) => a.seconds - b.seconds);
        return rows;
    }
    function row(index) {
        if (liveRows) return liveRows[index] ?? null;
        if (appliedSearch !== searchKey) return null;
        return pages[Math.floor(index / 50)]?.[index % 50] ?? null;
    }
    function requestRow(index) { if (index >= 0) requestPage(Math.floor(index / 50)); }
    function requestPage(page) {
        if (!live || !controller || !report || report.today_apps || appliedSearch !== searchKey || (pages[page] && !dirtyPages[page]) || pending[page]) return;
        const slot = page % 3;
        const nextPending = Object.assign({}, pending);
        if (slots[slot] !== undefined) delete nextPending[slots[slot]];
        nextPending[page] = true; pending = nextPending;
        slots = Object.assign({}, slots, {[slot]: page});
        controller.requestOperation(Object.assign({}, selection, {operation: "app_list", metric: report.metric ?? "screen_time", current_only: currentOnly, search: appliedSearch, sort: sort, offset: page * 50, limit: 50, request_token: generation + page}), resultPrefix + slot);
    }
    function accept() {
        if (appliedSearch !== searchKey) return;
        for (let slot = 0; slot < 3; slot++) {
            const result = controller?.results[resultPrefix + slot];
            if (!result?.request_token?.startsWith(generation)) continue;
            const page = Math.floor(result.offset / 50);
            if (result.request_token !== generation + page || !pending[page]) continue;
            let nextOrder = order.filter(value => value !== page).concat(page);
            const next = Object.assign({}, pages, {[page]: result.apps});
            while (nextOrder.length > 3) delete next[nextOrder.shift()];
            const nextDirty = Object.assign({}, dirtyPages); delete nextDirty[page]; dirtyPages = nextDirty;
            const nextPending = Object.assign({}, pending); delete nextPending[page];
            pending = nextPending; order = nextOrder; total = result.total; pages = next;
            if (page === 0) searchFailed = false;
        }
    }
    Timer { id: debounce; interval: 150; onTriggered: root.reset() }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onResultsChanged() { root.accept(); }
        function onErrorMessageChanged() {
            if (root.appliedSearch && root.pending[0] && !root.pages[0] && root.controller.errorMessage)
                root.searchFailed = true;
        }
    }
}
