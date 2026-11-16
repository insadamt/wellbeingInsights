// Persistent overview list preserves search/scroll during app inspection; depends on report transitions and DMS virtualization.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates

DListView {
    id: root
    objectName: "wellbeingOverview"
    property var report: null
    property bool live: false
    property bool loading: false
    property string selectionKind: "day"
    property bool immediate: false
    property string searchText: ""
    readonly property var shown: transition.displayed
    property var controller: null
    property var selection: ({kind: "day"})
    signal appRequested(string appId)
    signal periodRequested(var selection)
    function resetForOpening() { searchText = ""; currentIndex = -1; resetScroll(); }
    clip: true
    spacing: Theme.spacingXS
    model: cache.total
    reuseItems: true
    fadeInitialRows: false
    AppPageCache { id: cache; controller: root.controller; selection: root.selection; report: root.shown; live: root.live; search: root.searchText }
    ReportTransition { id: transition; incoming: root.report; live: root.live; immediate: root.immediate || root.shown?.period === "day" && root.report?.period === "day" && root.shown?.current.start === root.report?.current.start }
    header: Column {
        width: root.width
        spacing: Theme.spacingM
        opacity: transition.contentOpacity
        Row {
            visible: root.loading
            spacing: Theme.spacingS
            DSpinner { width: Theme.iconSizeSmall; height: width; running: root.live && root.loading }
            StyledText { text: I18n.trFor("wellbeingInsights", "Loading statistics…"); color: Theme.surfaceVariantText }
        }
        StatisticsCards { width: parent.width; report: root.shown; period: root.selectionKind }
        Loader {
            property real retainedHeight: 0
            readonly property bool hasChart: !!root.shown && root.shown.period !== "day"
            width: parent.width
            height: hasChart ? (active ? implicitHeight : retainedHeight) : 0
            active: root.live && hasChart
            visible: hasChart
            // Preserve list geometry while hidden without retaining a chart renderer.
            onImplicitHeightChanged: if (active && implicitHeight > 0) retainedHeight = implicitHeight
            sourceComponent: UsageChart {
                live: root.live && !root.loading
                period: root.shown?.period ?? "day"
                buckets: Dates.chartBuckets(root.shown)
                scrollHost: root
                onBucketActivated: next => root.periodRequested(next)
            }
        }
        Row {
            width: parent.width
            spacing: Theme.spacingS
            DIcon { name: "apps"; size: Theme.iconSizeMedium; color: Theme.primary }
            StyledText { text: I18n.trFor("wellbeingInsights", "App usage"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium }
            StyledText { anchors.verticalCenter: parent.verticalCenter; text: String(cache.total); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
        }
        DTextField {
            width: parent.width
            text: root.searchText
            leftIconName: "search"
            placeholderText: I18n.trFor("wellbeingInsights", "Search apps")
            showClearButton: true
            onTextChanged: root.searchText = text
        }
        StyledText {
            width: parent.width
            visible: !root.loading && cache.total === 0
            text: root.searchText ? I18n.trFor("wellbeingInsights", "No apps match your search") : I18n.trFor("wellbeingInsights", "No app usage recorded")
            horizontalAlignment: Text.AlignHCenter
            color: Theme.surfaceVariantText
        }
        Item { width: parent.width; height: Theme.spacingXS }
    }
    delegate: AppUsageRow {
        id: appRow
        property bool pooled: false
        required property int index
        width: root.width
        app: cache.row(index) ?? ({id: "", name: I18n.trFor("wellbeingInsights", "Loading…"), seconds: 0, share: 0})
        enabled: !!cache.row(index)
        comparison: root.shown?.comparison
        omitComparison: root.shown?.period === "all"
        firstInGroup: index === 0
        lastInGroup: index === cache.total - 1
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
