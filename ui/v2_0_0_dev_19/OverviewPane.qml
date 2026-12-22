// Persistent overview list preserves search/scroll during app inspection; hosts search right beside the app list.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "Comparison.js" as Comparison

DListView {
    id: root
    objectName: "wellbeingOverview"
    property var report: null
    property bool live: false
    property bool loading: false
    property string metric: "screen_time"
    property string selectionKind: "day"
    property bool immediate: false
    property string searchText: ""
    readonly property bool searching: cache.searching || loading
    readonly property bool filtering: cache.searchKey !== ""
    readonly property var shown: transition.displayed
    property var searchField: null
    property var controller: null
    property var selection: ({kind: "day"})
    onLiveChanged: if (!live) { stopMomentum(); savedY = contentY; }
    signal appRequested(string appId)
    signal periodRequested(var selection)
    function revealSearch() {
        const slot = searchViewport.slot;
        if (!slot) return;
        const top = slot.mapToItem(root.contentItem, 0, 0).y;
        root.revealRange(top, top + slot.height);
    }
    function focusSearch() { revealSearch(); searchField?.focusSearch(); }
    function resetForOpening() { searchText = ""; if (searchField) searchField.text = ""; currentIndex = -1; resetScroll(); }
    function resetSearchScroll() {
        if (searchField?.getActiveFocus()) Qt.callLater(() => { if (searchField?.getActiveFocus()) revealSearch(); });
        else resetScroll();
    }
    onFilteringChanged: resetSearchScroll()
    onSearchTextChanged: if (filtering) resetSearchScroll()
    function openFirstMatch() {
        if (cache.searchKey !== cache.appliedSearch || cache.searchFailed) { cache.reset(); return; }
        if (searching) return;
        const app = filtering ? cache.row(0) : null;
        if (!app) return;
        currentIndex = 0;
        appRequested(app.canonical_id ?? app.id);
    }
    clip: true
    spacing: Theme.spacingXS
    model: filtering && (searching || cache.searchFailed) ? 0 : cache.total
    reuseItems: true
    fadeInitialRows: false
    AppPageCache { id: cache; controller: root.controller; selection: root.selection; report: root.shown; live: root.live; search: root.searchText }
    ReportTransition { id: transition; incoming: root.report; live: root.live; immediate: root.immediate || root.shown?.period === "day" && root.report?.period === "day" && root.shown?.current.start === root.report?.current.start }
    header: Column {
        id: overviewHeader
        width: root.width
        spacing: Theme.spacingM
        bottomPadding: root.count > 0 ? Theme.spacingS : 0
        opacity: transition.contentOpacity
        InsightsSummary { width: parent.width; report: root.shown; period: root.selectionKind; selectedMetric: root.metric; loading: root.loading }
        Loader {
            readonly property bool hasChart: root.selectionKind !== "day" && !!root.shown && root.shown.period !== "day"
            width: parent.width
            height: visible ? implicitHeight : 0
            active: hasChart
            visible: hasChart
            sourceComponent: UsageChart {
                live: root.live
                period: root.shown?.period ?? "day"
                metric: root.shown?.metric ?? "screen_time"
                buckets: Dates.chartBuckets(root.shown)
                scrollHost: root
                onBucketActivated: next => root.periodRequested(next)
            }
        }
        Item {
            id: listHeaderBar
            width: parent.width
            readonly property bool wideBar: width >= 540
            readonly property real fieldHeight: Math.max(36, Theme.buttonHeightXS)
            height: wideBar ? Math.max(listTitleRow.implicitHeight, fieldHeight)
                : listTitleRow.implicitHeight + Theme.spacingS + fieldHeight
            Row {
                id: listTitleRow
                anchors.left: parent.left
                anchors.verticalCenter: listHeaderBar.wideBar ? parent.verticalCenter : undefined
                anchors.top: listHeaderBar.wideBar ? undefined : parent.top
                spacing: Theme.spacingS
                Item {
                    width: Theme.iconSizeMedium
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    DIcon { visible: !root.searching; name: "apps"; size: parent.width; color: Theme.primary }
                    DSpinner {
                        anchors.fill: parent
                        running: root.live && root.searching
                        visible: running
                        Accessible.name: root.filtering ? I18n.trFor("wellbeingInsights", "Searching…") : I18n.trFor("wellbeingInsights", "Loading statistics…")
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.filtering ? I18n.trFor("wellbeingInsights", "Matching apps") : I18n.trFor("wellbeingInsights", root.shown?.metric && root.shown.metric !== "screen_time" ? "Apps" : "App usage")
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightMedium
                }
                Rectangle {
                    visible: !root.searching && cache.total > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: countText.implicitWidth + Theme.spacingS * 2
                    height: countText.implicitHeight + 4
                    radius: height / 2
                    color: Theme.withAlpha(Theme.primary, 0.12)
                    StyledText {
                        id: countText
                        anchors.centerIn: parent
                        text: String(cache.total)
                        color: Theme.primary
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Theme.fontWeightMedium
                    }
                }
            }
            Item {
                id: fieldSlot
                height: listHeaderBar.fieldHeight
                anchors.right: parent.right
                anchors.top: listHeaderBar.top
                anchors.topMargin: listHeaderBar.wideBar ? (listHeaderBar.height - listHeaderBar.fieldHeight) / 2
                    : listTitleRow.implicitHeight + Theme.spacingS
                width: listHeaderBar.wideBar ? Math.min(300, Math.max(200, parent.width - listTitleRow.implicitWidth - Theme.spacingM)) : parent.width
                Component.onCompleted: searchViewport.slot = fieldSlot
            }
        }
        Column {
            width: parent.width
            visible: !root.searching && (cache.searchFailed || cache.total === 0)
            spacing: Theme.spacingS
            topPadding: Theme.spacingM
            DIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: cache.searchFailed ? "error_outline" : root.filtering ? "search_off" : "query_stats"
                size: Theme.iconSizeLarge
                color: cache.searchFailed ? Theme.error : Theme.surfaceVariantText
            }
            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: cache.searchFailed ? I18n.trFor("wellbeingInsights", "Search failed. Press Enter to retry.")
                    : root.filtering ? I18n.trFor("wellbeingInsights", "No matching apps in this period")
                    : root.shown?.metric && root.shown.metric !== "screen_time"
                    ? I18n.trFor("wellbeingInsights", root.shown.current.observed_days ? "No activity recorded" : "No tracking data for this period")
                    : I18n.trFor("wellbeingInsights", "No app usage recorded")
                color: Theme.surfaceVariantText
                wrapMode: Text.WordWrap
            }
            DButton {
                anchors.horizontalCenter: parent.horizontalCenter
                objectName: "wellbeingSearchRecovery"
                visible: root.filtering
                text: cache.searchFailed ? I18n.trFor("wellbeingInsights", "Retry") : I18n.trFor("wellbeingInsights", "Clear search")
                variant: "tonal"
                buttonHeight: Theme.buttonHeightXS
                onClicked: {
                    root.focusSearch();
                    if (cache.searchFailed) cache.reset();
                    else root.searchField.clear();
                }
            }
        }
    }
    // A ListView can focus its current delegate when the search model changes. Keep the editor
    // outside that focus scope, positioned over the same header slot as the list scrolls.
    Item {
        id: searchViewport
        parent: root.parent
        anchors.fill: root
        clip: true
        z: 1
        visible: root.visible && root.live && !!slot
        enabled: root.enabled
        property Item slot: null
        readonly property point position: {
            if (!slot) return Qt.point(0, 0);
            root.contentX; root.contentY; root.width; root.height;
            slot.x; slot.y; slot.parent.x; slot.parent.y; slot.parent.parent.y;
            return slot.mapToItem(searchViewport, 0, 0);
        }
        AppSearchField {
            id: usageSearch
            objectName: "wellbeingUsageSearch"
            x: searchViewport.position.x
            y: searchViewport.position.y
            width: searchViewport.slot?.width ?? 0
            height: searchViewport.slot?.height ?? 0
            controlHeight: height
            opacity: transition.contentOpacity
            Component.onCompleted: root.searchField = usageSearch
            onTextChanged: root.searchText = text
            onAccepted: root.openFirstMatch()
        }
    }
    delegate: AppUsageRow {
        id: appRow
        property bool pooled: false
        required property int index
        width: root.width
        rank: index + 1
        app: cache.row(index) ?? ({id: "", name: I18n.trFor("wellbeingInsights", "Loading…"), seconds: 0, share: 0})
        enabled: !!cache.row(index)
        metric: root.shown?.metric ?? "screen_time"
        comparison: root.shown?.comparison
        period: root.shown?.period ?? root.selectionKind
        // Per-app changes follow the totals: no percentage until the comparison is fair.
        omitComparison: !Comparison.hasPercent(root.shown?.comparison_basis, root.shown?.period ?? root.selectionKind)
        Component.onCompleted: cache.requestRow(index)
        onIndexChanged: if (!pooled && index >= 0) cache.requestRow(index)
        ListView.onPooled: pooled = true
        ListView.onReused: { pooled = false; cache.requestRow(index); }
        Connections {
            target: cache
            function onPagesChanged() { Qt.callLater(() => { if (root.live && !appRow.pooled && appRow.visible && appRow.index >= 0) cache.requestRow(appRow.index); }); }
        }
        onInspectRequested: appId => { root.currentIndex = index; root.appRequested(appId); }
    }
    footer: Item { width: root.width; height: Theme.spacingL }
}
