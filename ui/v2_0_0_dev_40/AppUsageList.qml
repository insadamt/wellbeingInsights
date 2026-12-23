// Screen time page body: the period's reading, its history and rhythm, then every app used in it. The list pages
// through the archive as it scrolls, so hundreds of apps cost the same as ten. Depends on AppPageCache.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Buckets.js" as Buckets
import "Comparison.js" as Comparison
import "Ink.js" as Ink
import "Presentation.js" as Dates

DListView {
    id: root
    objectName: "wellbeingOverview"
    property var report: null
    property bool live: false
    property bool loading: false
    property string metric: "screen_time"
    property var selection: ({kind: "day"})
    property string today: ""
    property int firstDay: 1
    property var controller: null
    property string searchText: ""
    property string error: ""
    readonly property string period: report?.period ?? selection.kind
    readonly property bool screenTime: metric === "screen_time"
    readonly property var current: report?.current ?? null
    readonly property bool searching: cache.searching
    readonly property bool filtering: cache.searchKey !== ""
    readonly property bool comparable: !!report?.comparison?.available
    readonly property bool fair: comparable && Comparison.hasPercent(report?.comparison_basis, period)
    // Yesterday's total is known at every minute, but not how the apps shared it, so they only compare whole days.
    readonly property bool runningDay: period === "day" && Comparison.mode(report?.comparison_basis, period) === "elapsed"
    readonly property var hours: report?.hours ?? []
    readonly property var activeHours: hours.filter(value => value > 0)
    readonly property bool hourly: period === "day" && screenTime && activeHours.length > 0
    readonly property var buckets: period === "day" ? [] : Dates.chartBuckets(report)
    readonly property var trend: (report?.trend ?? []).map(entry => ({start: entry.start, end: entry.end, observed: entry.observed, value: entry.values?.[metric] ?? entry.values?.total ?? 0}))
    readonly property var columnWidths: ({
        value: Theme.fontSizeMedium * 5, share: Theme.fontSizeMedium * 3.6, change: Theme.fontSizeMedium * room.of(cache.loaded.map(app => app.delta)),
        bar: width * 0.26, showsBar: width > Theme.fontSizeMedium * 40, showsChange: fair && !runningDay && width > Theme.fontSizeMedium * 28
    })
    signal appRequested(string appId)
    signal periodRequested(var selection)
    signal searchCleared()
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function measure(value) { return value === null || value === undefined ? "—" : Dates.measurement(value, metric); }
    function change(delta) { return comparable ? delta ?? null : null; }
    function openFirstMatch() {
        if (cache.searchKey !== cache.appliedSearch || cache.searchFailed) { cache.reset(); return; }
        const app = filtering && !searching ? cache.row(0) : null;
        if (app) appRequested(app.canonical_id ?? app.id);
    }

    clip: true
    model: filtering && (searching || cache.searchFailed) ? 0 : cache.total
    reuseItems: true
    fadeInitialRows: false
    onLiveChanged: if (!live) { stopMomentum(); savedY = contentY; }
    ChangeRoom { id: room }
    AppPageCache { id: cache; currentOnly: true; reportFiltered: true; controller: root.controller; selection: root.selection; report: root.report; live: root.live; search: root.searchText }

    header: Column {
        x: Theme.spacingM
        width: root.width - Theme.spacingM * 2
        spacing: Theme.spacingXL
        bottomPadding: 0

        Headline {
            objectName: "wellbeingOverviewSummary"
            width: parent.width
            label: Comparison.heading(text => root.tr(text), root.tr(Dates.metricLabel(root.metric)), root.selection, root.today, root.firstDay, Qt.locale())
            value: Dates.reportValue(root.report, "total")
            number: root.current?.total ?? 0
            loading: root.report === null && root.loading
            period: root.period
            basis: root.report?.comparison_basis ?? null
            delta: root.change(root.report?.total_delta)
            exact: Dates.deltaTime(root.change(root.report?.total_delta), root.metric)
            comparison: Comparison.phrase(text => root.tr(text), basis, root.period, root.comparable && root.report?.previous?.total !== undefined ? root.measure(root.report.previous.total) : "")
            stats: {
                const rows = [], report = root.report, current = root.current;
                if (root.screenTime) rows.push({label: root.tr("In apps"), value: current ? Dates.compactDuration(current.app_usage ?? 0) : "—", delta: root.change(report?.app_usage_delta), exact: Dates.deltaTime(root.change(report?.app_usage_delta), root.metric)});
                if (root.period === "day") {
                    rows.push({label: root.tr("Apps used"), value: report ? String((report.today_apps ?? report.apps ?? []).filter(app => app.seconds > 0).length) : "—"});
                    if (root.hourly) {
                        const busiest = root.hours.reduce((best, value, hour) => (value ?? 0) > (root.hours[best] ?? 0) ? hour : best, 0);
                        rows.push({label: root.tr("Active hours"), value: String(root.activeHours.length)});
                        rows.push({label: root.tr("Busiest hour"), value: String(busiest).padStart(2, "0") + ":00", detail: root.measure(root.hours[busiest])});
                    }
                    return rows;
                }
                rows.push({label: root.tr("Daily average"), value: current?.observed_days ? root.measure(current.total / current.observed_days) : "—", detail: current?.observed_days ? root.tr("per recorded day") : ""});
                rows.push({label: root.tr("Busiest day"), value: current?.peak ? root.measure(current.peak.active) : "—", detail: current?.peak?.date ? Buckets.title(current.peak.date, Qt.locale()) : ""});
                if (current?.observed_days) rows.push({label: root.tr("Active days"), value: String(current.active_days ?? 0), detail: root.tr("of %1 recorded").arg(current.observed_days)});
                return rows;
            }
        }
        HistorySection {
            width: parent.width
            visible: root.report !== null && (root.hourly || root.period !== "day" || root.trend.length > 0)
            title: root.hourly ? root.tr("By hour") : root.period === "day" ? root.tr("Last 7 days") : root.tr("History")
            note: root.hourly ? root.tr("Measured from the focused screen, so the hours can differ slightly from the daily total.") : ""
            selection: root.selection
            today: root.today
            firstDay: root.firstDay
            scrollHost: root
            time: root.screenTime
            keys: root.hourly ? Array.from({length: 24}, (_, hour) => String(hour).padStart(2, "0") + ":00") : root.period === "day" ? root.trend.map(entry => entry.start) : root.buckets.map(bucket => bucket.date)
            values: root.hourly ? root.hours : root.period === "day" ? root.trend.map(entry => entry.observed === false ? null : entry.value) : root.buckets.map(bucket => bucket.observed_days ? bucket.seconds : null)
            ghost: root.hourly ? root.report?.hours_ghost ?? [] : root.period === "day" ? [] : root.report?.ghost ?? []
            trend: root.hourly || root.period !== "day" ? root.trend : []
            opensAny: !root.hourly
            formatValue: value => root.measure(value)
            formatTick: value => root.screenTime ? Dates.axisDuration(value) : root.measure(value)
            onOpened: next => root.periodRequested(next)
        }
        PatternSections {
            width: parent.width
            report: root.report
            year: Number((root.current?.start ?? root.today).slice(0, 4))
            today: root.today
            firstDay: root.firstDay
            note: root.report?.rhythm ? root.tr("Hours are measured from the focused screen; days come from screen time.") : ""
            formatValue: value => root.measure(value)
            onOpened: next => root.periodRequested(next)
        }

        // ===== List header =====
        Column {
            width: parent.width
            spacing: Theme.spacingXS
            SectionTitle {
                width: parent.width
                title: root.filtering ? root.tr("Matching apps") : root.tr("Apps")
                count: !root.searching && cache.total > 0 ? String(cache.total) : ""
                DSpinner { anchors.verticalCenter: parent.verticalCenter; size: Theme.iconSizeSmall; visible: root.live && root.searching; Accessible.name: root.tr("Searching") }
            }
            Item {
                id: columnHead
                visible: root.count > 0
                width: parent.width
                height: Theme.fontSizeSmall + Theme.spacingS
                readonly property real edge: Theme.iconSizeSmall + Theme.spacingS
                component Head: Caption { horizontalAlignment: Text.AlignRight }
                Head { id: headChange; visible: root.columnWidths.showsChange; anchors.right: parent.right; anchors.rightMargin: columnHead.edge; width: visible ? root.columnWidths.change : 0; text: root.tr("Change") }
                Head { id: headShare; anchors.right: headChange.left; width: root.columnWidths.share; text: root.tr("Share") }
                Head { anchors.right: headShare.left; width: root.columnWidths.value; text: root.screenTime ? root.tr("Time") : root.tr("Count") }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line) }
            }
            EmptyState {
                width: parent.width
                visible: root.report !== null && !root.searching && (cache.searchFailed || cache.total === 0)
                iconName: cache.searchFailed ? "error" : root.filtering ? "search_off" : "query_stats"
                fault: cache.searchFailed
                text: cache.searchFailed ? root.tr("The search did not finish") : root.filtering ? root.tr("No app matches “%1” in this period").arg(root.searchText)
                    : root.screenTime ? root.tr("No app use recorded in this period") : root.tr("Nothing recorded in this period")
                actionName: "wellbeingSearchRecovery"
                actionText: cache.searchFailed ? root.tr("Try again") : root.filtering ? root.tr("Clear search") : ""
                onActivated: if (cache.searchFailed) cache.reset(); else root.searchCleared()
            }
            Notice { width: parent.width; fault: true; text: root.error }
        }
    }
    delegate: Item {
        id: slot
        property bool pooled: false
        required property int index
        width: root.width
        height: row.height
        Component.onCompleted: cache.requestRow(index)
        onIndexChanged: if (!pooled && index >= 0) cache.requestRow(index)
        ListView.onPooled: pooled = true
        ListView.onReused: { pooled = false; cache.requestRow(index); }
        Connections {
            target: cache
            function onPagesChanged() { Qt.callLater(() => { if (root.live && !slot.pooled && slot.visible && slot.index >= 0) cache.requestRow(slot.index); }); }
        }
        AppUsageRow {
            id: row
            x: Theme.spacingM
            width: parent.width - Theme.spacingM * 2
            app: cache.row(slot.index) ?? ({id: "", name: "", seconds: 0, share: 0})
            enabled: !!cache.row(slot.index)
            metric: root.report?.metric ?? root.metric
            fair: root.fair
            columns: root.columnWidths
            last: slot.index === root.count - 1
            onInspectRequested: appId => { root.currentIndex = slot.index; root.appRequested(appId); }
        }
    }
    footer: Item { width: root.width; height: Theme.spacingL }
}
