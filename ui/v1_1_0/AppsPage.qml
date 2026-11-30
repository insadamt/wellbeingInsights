// Keeps catalog state and app inspection in one destination; depends on AppManager, shared period controls and guarded app_query results.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "ViewState.js" as ViewState

Item {
    id: root
    objectName: "wellbeingAppsPage"
    required property var controller
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    readonly property string metric: controller?.metric ?? "screen_time"
    onMetricChanged: refreshDetail()
    property bool live: false
    property bool detailOpen: false
    property string appId: ""
    property string detailSourceId: ""
    property var report: null
    property string requestToken: ""
    property int serial: 0
    property bool loading: false
    readonly property bool inspecting: detailOpen
    signal selectionRequested(var selection)
    onSelectionChanged: refreshDetail()
    onLiveChanged: { if (live) refreshDetail(); else navigation.cancelEditor(); }
    function inspect(id) {
        if (id !== appId) { report = null; detailSourceId = ""; }
        appId = id; detailOpen = true;
        refreshDetail();
        Qt.callLater(() => details.panel?.focusBack());
    }
    function refreshDetail() {
        if (!live || !inspecting || !appId || !controller) return;
        loading = true;
        requestToken = "catalogApp:" + Date.now() + ":" + (++serial);
        controller.requestAppQuery(appId, Object.assign({}, selection, {request_token: requestToken, source_id: detailSourceId, metric: metric}), "managerApp");
    }
    function closeDetail() {
        detailOpen = false; requestToken = ""; loading = false;
        manager.focusCatalog();
    }
    function selectForMerge(id) { closeDetail(); manager.selectForMerge(id); }
    function focusSearch() { if (!inspecting) manager.focusSearch(); }
    function resetForOpening() { closeDetail(); appId = ""; detailSourceId = ""; report = null; manager.resetForOpening(); }
    function handleEscape() {
        if (navigation.editorOpen) { navigation.cancelEditor(); return true; }
        if (inspecting) { closeDetail(); return true; }
        return manager.handleEscape();
    }
    Connections {
        target: root.controller
        function onResultsChanged() {
            const result = root.controller.results.managerApp;
            if (ViewState.matches(result, root.requestToken, root.appId)) { root.report = result; root.loading = false; }
        }
        function onActivityChanged() { if (root.metric !== "screen_time") root.refreshDetail(); }
        function onArchiveChanged() { root.refreshDetail(); }
        function onErrorMessageChanged() { if (root.controller.errorMessage) root.loading = false; }
    }
    Column {
        id: heading
        width: parent.width
        spacing: Theme.spacingS
        StyledText { text: I18n.trFor("wellbeingInsights", "Apps"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium }
        PeriodNavigation {
            id: navigation
            width: parent.width
            visible: root.inspecting
            selection: root.selection
            report: root.report
            today: root.controller?.currentDate || Dates.dateKey(new Date())
            firstDay: root.controller?.firstDayOfWeek ?? 1
            maximumCalendarHeight: Math.max(120, Math.min(360, root.height - 300))
            live: root.live && root.inspecting
            onSelectionRequested: next => root.selectionRequested(next)
        }
        StyledText { width: parent.width; visible: root.inspecting && !!root.controller?.errorMessage; text: root.controller?.errorMessage ?? ""; color: Theme.error; wrapMode: Text.WordWrap }
    }
    Item {
        anchors.top: heading.bottom; anchors.topMargin: Theme.spacingM
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        AppManager {
            id: manager
            width: parent.width
            height: parent.height
            controller: root.controller
            selection: root.selection
            visible: !root.inspecting
            live: root.live && visible
            onAppRequested: id => root.inspect(id)
            transform: Translate { x: catalogMotion.offset }
            PageMotion { id: catalogMotion; target: manager; shown: root.live && !root.inspecting; direction: -1 }
        }
        Loader {
            id: details
            readonly property AppDetails panel: item as AppDetails
            active: root.appId !== ""
            opacity: 1
            visible: root.inspecting
            enabled: root.inspecting
            transform: Translate { x: detailMotion.offset }
            PageMotion { id: detailMotion; target: details; shown: root.live && root.inspecting }
            anchors.right: parent.right
            width: parent.width
            height: parent.height
            sourceComponent: AppDetails {
                appId: root.appId
                report: root.report
                sourceId: root.detailSourceId
                onSourceRequested: sourceId => { root.detailSourceId = sourceId; root.refreshDetail(); }
                loading: root.loading
                live: root.live && root.inspecting
                onCloseRequested: root.closeDetail()
                onPeriodRequested: next => root.selectionRequested(next)
                onMergeRequested: id => root.selectForMerge(id)
            }
        }
    }
}
