// Independent CSV period draft; depends on existing query semantics so export dates match analytics exactly.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "ViewState.js" as ViewState

Column {
    id: root
    property string queryKey: "archiveExport"
    required property var controller
    property var initialSelection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property var selection: Object.assign({}, initialSelection)
    property var report: null
    property bool live: false
    property bool embedded: false
    property string requestToken: ""
    property int serial: 0
    property bool loading: false
    property bool queryFailed: false
    readonly property bool ready: ViewState.matches(report, requestToken) && !loading
    readonly property var range: ready ? {start: report.current.start, end: report.current.end} : null
    readonly property string feedback: loading ? I18n.trFor("wellbeingInsights", "Checking dates…") : queryFailed ? I18n.trFor("wellbeingInsights", "Could not load the export period. Choose dates to try again.") : ""
    readonly property string currentDate: controller?.currentDate ?? ""
    readonly property int firstDay: controller?.firstDayOfWeek ?? 1
    onCurrentDateChanged: if (live) refresh()
    onFirstDayChanged: if (live) refresh()
    spacing: Theme.spacingS
    onLiveChanged: { if (live) refresh(); if (!live) navigation.cancelEditor(); }
    Component.onCompleted: if (live) refresh()
    function refresh() {
        if (!controller || !live) return;
        loading = true; queryFailed = false; requestToken = "export:" + Date.now() + ":" + (++serial);
        controller.requestQuery(Object.assign({}, selection, {request_token: requestToken}), queryKey);
    }
    function reset(next) { navigation.resetEditor(); selection = Object.assign({}, next); report = null; refresh(); }
    function handleEscape() { if (!navigation.editorOpen) return false; navigation.cancelEditor(); return true; }
    Connections {
        target: root.controller
        function onResultsChanged() {
            const result = root.controller.results[root.queryKey];
            if (ViewState.matches(result, root.requestToken)) { root.report = result; root.loading = false; root.queryFailed = false; }
        }
        function onArchiveChanged() { root.refresh(); }
        function onErrorMessageChanged() {
            if (root.loading && root.controller.errorMessage) { root.loading = false; root.queryFailed = true; }
        }
    }
    PeriodNavigation {
        id: navigation
        width: parent.width
        selection: root.selection
        report: root.report
        today: root.controller?.currentDate || Dates.dateKey(new Date())
        firstDay: root.controller?.firstDayOfWeek ?? 1
        live: root.live
        compactSelector: true
        embedded: root.embedded
        maximumCalendarHeight: 320
        onSelectionRequested: next => {
            if (Dates.validSelection(next, today)) { root.selection = next; root.refresh(); }
        }
    }
}
