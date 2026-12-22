// The app catalog as one continuous list: 50-row pages arrive as rows come into view and stay for the visit.
// A new search, order or catalog change starts over but keeps the visible rows until the first page is back.
import QtQuick

Item {
    id: root
    visible: false
    property var controller: null
    property bool live: false
    property string search: ""
    property string sort: "name"
    property var rows: ({})
    property int total: 0
    property bool loaded: false
    property string token: ""
    property int serial: 0
    property int asked: -1
    property var waiting: []
    readonly property string question: search.trim() + "|" + sort
    readonly property int pageSize: 50

    onQuestionChanged: delay.restart()
    onLiveChanged: if (live) restart()
    function row(index) { return rows[index] ?? null; }
    function restart() { waiting = []; asked = -1; request(0, true); }
    function want(index) {
        const page = Math.floor(index / pageSize);
        if (!loaded || rows[page * pageSize] || asked === page || waiting.includes(page)) return;
        if (asked >= 0) waiting = waiting.concat(page);
        else request(page, false);
    }
    function request(page, fresh) {
        if (!live || !controller) return;
        asked = page;
        token = (fresh ? "fresh:" : "more:") + Date.now() + ":" + (++serial);
        controller.requestOperation({operation: "catalog_list", search: search.trim(), sort: sort, offset: page * pageSize, limit: pageSize, request_token: token}, "managerCatalog");
    }
    Timer { id: delay; interval: 140; onTriggered: root.restart() }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onResultsChanged() {
            const page = root.controller.results?.managerCatalog;
            if (!root.token || page?.request_token !== root.token) return;
            const next = root.token.startsWith("fresh:") ? {} : Object.assign({}, root.rows);
            page.apps.forEach((app, index) => { next[page.offset + index] = app; });
            root.token = "";
            root.asked = -1;
            root.rows = next;
            root.total = page.total;
            root.loaded = true;
            if (root.waiting.length) {
                const following = root.waiting[0];
                root.waiting = root.waiting.slice(1);
                root.request(following, false);
            }
        }
        function onCatalogChanged() { delay.restart(); }
    }
}
