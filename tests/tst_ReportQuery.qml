// When a page may reuse its last report and when it has to ask again. Runs ReportQuery on a stand-in controller.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_41" as UI

TestCase {
    id: suite
    name: "ReportQuery"
    Component {
        id: controllerType
        QtObject {
            property var results: ({})
            property var answers: ({})
            property int evidence: 0
            property int requests: 0
            property string errorMessage: ""
            signal actionFailed(string operation, string message, string token)
            function requestOperation(request, key) {
                requests++;
                results = Object.assign({}, results, {[key]: {request_token: request.request_token, number: requests}});
            }
        }
    }
    Component { id: queryType; UI.ReportQuery { key: "report"; keeps: 60000; request: ({operation: "overview_query", kind: "day"}) } }

    function open(controller, extra) {
        const query = createTemporaryObject(queryType, suite, Object.assign({controller: controller, live: true}, extra));
        wait(1);
        return query;
    }
    function test_a_fresh_report_is_reused() {
        const controller = createTemporaryObject(controllerType, suite);
        compare(open(controller).report.number, 1);
        const again = open(controller);
        compare(controller.requests, 1);
        compare(again.report.number, 1);
        verify(!again.loading);
    }
    function test_anything_recorded_asks_again() {
        const controller = createTemporaryObject(controllerType, suite);
        const query = open(controller);
        controller.evidence++;
        compare(open(controller).report.number, 2);
        query.refresh();
        compare(controller.requests, 3);
    }
    function test_old_other_or_cleared_answers_are_not_reused() {
        const controller = createTemporaryObject(controllerType, suite);
        open(controller);
        controller.answers.report.time -= 61000;
        open(controller);
        compare(controller.requests, 2);
        open(controller, {request: {operation: "overview_query", kind: "week"}});
        compare(controller.requests, 3);
        controller.results = {};
        open(controller, {request: {operation: "overview_query", kind: "week"}});
        compare(controller.requests, 4);
        open(controller, {keeps: 0, request: {operation: "overview_query", kind: "week"}});
        compare(controller.requests, 5);
    }
}
