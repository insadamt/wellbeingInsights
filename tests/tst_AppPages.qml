// Bounded page-cache and asynchronous identity checks; depends only on QtTest and the real page-cache component.
import QtQuick
import QtTest
import "../ui/v0_8_7" as UI

TestCase {
    id: test
    name: "WellbeingAppPages"
    QtObject {
        id: controller
        property var results: ({})
        property var requests: []
        function requestOperation(request, key) { requests = requests.concat([{request: request, key: key}]); }
        function reply(task, name) {
            const apps = [];
            for (let i = 0; i < 50; i++) apps.push({id: name + i});
            results = Object.assign({}, results, {[task.key]: {apps: apps, total: 500, offset: task.request.offset, request_token: task.request.request_token}});
        }
    }
    UI.AppPageCache { id: cache; controller: controller; live: true }
    function init() {
        controller.results = {}; controller.requests = [];
        cache.report = {apps: [{id: "seed"}], apps_total: 500};
        cache.reset(); controller.requests = [];
    }
    function test_cacheNeverRetainsMoreThanThreePages() {
        for (let page = 1; page <= 6; page++) {
            cache.requestPage(page);
            controller.reply(controller.requests[controller.requests.length - 1], "page" + page);
            verify(Object.keys(cache.pages).length <= 3);
            verify(Object.values(cache.pages).reduce((sum, rows) => sum + rows.length, 0) <= 150);
        }
        compare(cache.row(300).id, "page60");
        compare(cache.row(0), null);
    }
    function test_oldPeriodResponseCannotReplaceCurrentRows() {
        cache.requestPage(1);
        const old = controller.requests[0];
        cache.reset();
        cache.requestPage(1);
        const latest = controller.requests[1];
        controller.reply(old, "old");
        compare(cache.row(50), null);
        controller.reply(latest, "new");
        compare(cache.row(50).id, "new0");
    }
    function test_samePeriodRefreshKeepsRowsUntilTheirReplacementArrives() {
        cache.requestPage(1);
        controller.reply(controller.requests[0], "before");
        cache.report = {apps: [{id: "updated-seed"}], apps_total: 500};
        compare(cache.total, 500);
        compare(cache.row(50).id, "before0");
        cache.requestRow(50);
        controller.reply(controller.requests[controller.requests.length - 1], "after");
        compare(cache.row(50).id, "after0");
        verify(Object.keys(cache.pages).length <= 3);
    }
    function test_hiddenCacheDoesNotRequestData() {
        cache.live = false;
        cache.requestPage(4);
        compare(controller.requests.length, 0);
        cache.live = true;
    }
}
