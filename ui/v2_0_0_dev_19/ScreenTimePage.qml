// Screen time, app openings or switches of a period, and one app in detail. The list stays alive behind an open app,
// so closing it returns to the same place. Depends on the daemon's query and app_query reports.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "Sources.js" as Sources

Page {
    id: root
    objectName: "digitalActivityScreenTime"
    readonly property string metric: controller?.metric ?? "screen_time"
    property string appId: ""
    property string sourceId: ""
    readonly property bool detailsOpen: appId !== ""
    readonly property var report: list.report
    readonly property var detailReport: detail.report?.app_id === appId ? detail.report : null
    property string search: ""
    signal combineRequested(string appId)
    title: detailsOpen ? detailReport?.app?.name ?? nameOf(appId) : ""
    backLabel: detailsOpen ? tr("Back to Screen time") : ""
    function tr(text) { return I18n.trFor(pluginId, text); }
    function nameOf(id) { return (list.report?.today_apps ?? list.report?.apps ?? []).find(app => (app.canonical_id ?? app.id) === id)?.name ?? ""; }

    function openApp(id) {
        if (!id) return;
        if (id !== appId) { detail.clear(); sourceId = ""; }
        appId = id;
        details.contentY = 0;
    }
    function goBack() {
        appId = "";
        sourceId = "";
        listMotion.direction = -1;
        listMotion.enter();
        (list.currentItem ?? list).forceActiveFocus();
    }
    function handleEscape() {
        if (detailsOpen) { goBack(); return true; }
        if (search !== "") { clearSearch(); return true; }
        return false;
    }
    property var searchField: null
    function clearSearch() { if (searchField) searchField.clear(); search = ""; }
    function focusSearch() { if (detailsOpen) return false; searchField?.focusSearch(); return true; }
    function resetForOpening() { appId = ""; sourceId = ""; clearSearch(); list.currentIndex = -1; list.resetScroll(); }

    mark: detailsOpen ? appMark : null
    actions: detailsOpen ? appActions : null
    filters: detailsOpen ? sources.length > 1 ? sourceFilter : null : listFilters
    readonly property var sources: detailReport?.app?.sources ?? []
    Component { id: appMark; ArchivedAppIcon { app: root.detailReport?.app ?? ({id: root.appId}); iconSize: Theme.iconSizeLarge - 4 } }
    Component {
        id: appActions
        DButton {
            objectName: "wellbeingCombineApp"
            variant: "text"
            buttonHeight: Theme.buttonHeightXS
            iconName: "merge"
            iconSize: Theme.iconSizeSmall + 2
            text: root.tr("Combine")
            tooltipText: root.tr("Count another app together with this one")
            enabled: root.detailReport !== null
            onClicked: root.combineRequested(root.detailReport.app.canonical_id)
        }
    }
    Component {
        id: sourceFilter
        FilterMenu {
            menuName: "wellbeingDetailSourceFilter"
            label: root.tr("Source")
            options: [{value: "", label: root.tr("All sources")}].concat(root.sources.map(source => ({value: source.raw_id, label: Sources.label(source, root.sources, text => root.tr(text))})))
            value: root.sourceId
            onChosen: value => root.sourceId = value
        }
    }
    Component {
        id: listFilters
        Row {
            spacing: Theme.spacingS
            SearchBox {
                id: field
                objectName: "wellbeingUsageSearch"
                placeholder: root.tr("Search apps")
                restWidth: Theme.fontSizeMedium * 9
                text: root.search
                Component.onCompleted: root.searchField = field
                onTextChanged: root.search = text
                onAccepted: list.openFirstMatch()
            }
            FilterMenu {
                menuName: "digitalActivityMetric"
                label: root.tr("Measure")
                iconName: "bar_chart"
                filters: false
                options: ["screen_time", "openings", "switches"].map(value => ({value: value, label: root.tr(Dates.metricLabel(value))}))
                value: root.metric
                onChosen: value => root.controller?.selectMetric(value)
            }
        }
    }

    ReportQuery {
        id: overview
        controller: root.controller
        live: root.live
        key: "window"
        entry: "query"
        request: Object.assign({}, root.selection, {metric: root.metric, current_only: true})
    }
    ReportQuery {
        id: detail
        controller: root.controller
        live: root.live && root.detailsOpen
        key: "windowApp"
        entry: "app"
        request: root.detailsOpen ? Object.assign({}, root.selection, {app_id: root.appId, source_id: root.sourceId, metric: root.metric}) : null
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onArchiveChanged() { overview.refresh(); detail.refresh(); }
        function onActivityChanged() { if (root.metric !== "screen_time") { overview.refresh(); detail.refresh(); } }
        function onScreensChanged() { if (root.metric === "screen_time" && root.selection.kind !== "day") overview.refresh(); }
    }

    AppUsageList {
        id: list
        anchors.fill: parent
        visible: !root.detailsOpen
        enabled: visible
        live: root.live && visible
        controller: root.controller
        report: overview.report && (overview.report.metric ?? "screen_time") === root.metric ? overview.report : null
        loading: overview.loading
        error: overview.error
        metric: root.metric
        selection: overview.answered ?? root.selection
        today: root.today
        firstDay: root.firstDay
        searchText: root.search
        onAppRequested: appId => root.openApp(appId)
        onPeriodRequested: next => root.selectionRequested(next)
        onSearchCleared: root.clearSearch()
        transform: Translate { x: listMotion.offset }
        PageMotion { id: listMotion; target: list; shown: false }
    }
    AppDetails {
        id: details
        anchors.fill: parent
        visible: root.detailsOpen
        report: root.detailReport
        loading: detail.loading
        sourceId: root.sourceId
        selection: detail.answered ?? root.selection
        today: root.today
        firstDay: root.firstDay
        onPeriodRequested: next => root.selectionRequested(next)
        onSourceRequested: sourceId => root.sourceId = sourceId
        transform: Translate { x: detailMotion.offset }
        PageMotion { id: detailMotion; target: details; shown: root.live && root.detailsOpen; distance: Theme.spacingXL }
    }
}
