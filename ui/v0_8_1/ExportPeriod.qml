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
    property string requestToken: ""
    property int serial: 0
    property bool loading: false
    readonly property bool ready: ViewState.matches(report, requestToken) && !loading
    readonly property string currentDate: controller?.currentDate ?? ""
    readonly property int firstDay: controller?.firstDayOfWeek ?? 1
    onCurrentDateChanged: if (live) refresh()
    onFirstDayChanged: if (live) refresh()
    spacing: Theme.spacingS
    onLiveChanged: { if (live) refresh(); if (!live) navigation.cancelEditor(); }
    Component.onCompleted: if (live) refresh()
    function refresh() {
        if (!controller || !live) return;
        loading = true; requestToken = "export:" + Date.now() + ":" + (++serial);
        controller.requestQuery(Object.assign({}, selection, {request_token: requestToken}), queryKey);
    }
    function reset(next) { navigation.resetEditor(); selection = Object.assign({}, next); report = null; refresh(); }
    function handleEscape() { if (!navigation.editorOpen) return false; navigation.cancelEditor(); return true; }
    Connections {
        target: root.controller
        function onResultsChanged() {
            const result = root.controller.results[root.queryKey];
            if (ViewState.matches(result, root.requestToken)) { root.report = result; root.loading = false; }
        }
        function onArchiveChanged() { root.refresh(); }
        function onErrorMessageChanged() { if (root.controller.errorMessage) root.loading = false; }
    }
    StyledText {
        width: parent.width
        text: root.selection.kind === "all" ? I18n.trFor("wellbeingInsights", "All time") : Dates.periodLabel(root.report?.current, root.selection.kind, Qt.locale())
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }
    PeriodNavigation {
        id: navigation
        width: parent.width
        selection: root.selection
        report: null
        today: root.controller?.currentDate || Dates.dateKey(new Date())
        firstDay: root.controller?.firstDayOfWeek ?? 1
        live: root.live
        maximumCalendarHeight: 320
        onSelectionRequested: next => {
            if (Dates.validSelection(next, today)) { root.selection = next; root.refresh(); }
        }
    }
}
