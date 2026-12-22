// One app over the shown period: its reading, rank and share, its history, and the sources it was combined from.
// A single day still shows the last thirty, so the page always answers "is that usual?".
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Buckets.js" as Buckets
import "Comparison.js" as Comparison
import "Presentation.js" as Dates
import "Sources.js" as Sources

DFlickable {
    id: root
    objectName: "wellbeingAppDetails"
    property var report: null
    property bool loading: false
    property string sourceId: ""
    property var selection: ({kind: "day"})
    property string today: ""
    property int firstDay: 1
    readonly property string metric: report?.metric ?? "screen_time"
    readonly property string period: report?.period ?? selection.kind
    readonly property bool screenTime: metric === "screen_time"
    readonly property var current: report?.current ?? null
    readonly property var sources: report?.app?.sources ?? []
    readonly property bool comparable: !!report?.comparison?.available
    readonly property var buckets: period === "day" ? report?.recent ?? [] : Dates.chartBuckets(report)
    signal periodRequested(var selection)
    signal sourceRequested(string sourceId)
    clip: true
    contentWidth: width
    contentHeight: body.implicitHeight + Theme.spacingL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function measure(value) { return value === null || value === undefined ? "—" : Dates.measurement(value, metric); }
    function change(delta) { return comparable ? delta ?? null : null; }
    function percent(value) { return value === null || value === undefined ? "—" : Number(value).toLocaleString(Qt.locale(), "f", value >= 10 ? 0 : 1) + "%"; }

    Column {
        id: body
        x: Theme.spacingM
        width: root.width - Theme.spacingM * 2
        spacing: Theme.spacingXL
        Headline {
            objectName: "wellbeingAppSummary"
            width: parent.width
            label: Comparison.heading(text => root.tr(text), root.screenTime ? root.tr("Used") : root.tr(Dates.metricLabel(root.metric)), root.selection, root.today, root.firstDay, Qt.locale())
            value: Dates.reportValue(root.report, "total")
            number: root.current?.total ?? 0
            loading: root.report === null
            period: root.period
            basis: root.report?.comparison_basis ?? null
            delta: root.change(root.report?.total_delta)
            exact: Dates.deltaTime(root.change(root.report?.total_delta), root.metric)
            comparison: root.comparable && root.report?.previous?.total !== undefined ? Comparison.phrase(text => root.tr(text), basis, root.period, root.measure(root.report.previous.total)) : ""
            stats: {
                const report = root.report, current = root.current, rows = [];
                const known = current !== null && (root.screenTime || current.observed_days > 0);
                rows.push({label: root.screenTime ? root.tr("Of screen time") : root.tr("Of all apps"), value: known ? root.percent(current.share ?? 0) : "—",
                    detail: report?.rank ? root.tr("#%1 of %2 apps").arg(report.rank.position).arg(report.rank.of) : ""});
                if (root.period === "day") return rows;
                rows.push({label: root.tr("Daily average"), value: current?.observed_days ? root.measure(current.total / current.observed_days) : "—", detail: root.tr("per recorded day")});
                rows.push({label: root.tr("Highest day"), value: current?.peak ? root.measure(current.peak.active) : "—", detail: current?.peak?.date ? Buckets.title(current.peak.date, Qt.locale()) : ""});
                rows.push({label: root.tr("Active days"), value: known ? String(current.active_days ?? 0) : "—", detail: root.tr("of %1 recorded").arg(current?.observed_days ?? 0)});
                return rows;
            }
        }
        HistorySection {
            width: parent.width
            visible: root.report !== null
            title: root.period === "day" ? root.tr("Last 30 days") : root.tr("History")
            selection: root.selection
            today: root.today
            firstDay: root.firstDay
            scrollHost: root
            time: root.screenTime
            keys: root.buckets.map(bucket => bucket.date)
            values: root.buckets.map(bucket => bucket.observed_days ? bucket.seconds : null)
            ghost: root.period === "day" ? [] : root.report?.ghost ?? []
            selected: root.period === "day" ? root.buckets.length - 1 : -1
            opensAny: true
            formatValue: value => root.measure(value)
            formatTick: value => root.screenTime ? Dates.axisDuration(value) : root.measure(value)
            onOpened: next => root.periodRequested(next)
        }
        Column {
            width: parent.width
            spacing: Theme.spacingS
            visible: root.sources.length > 1
            SectionTitle { width: parent.width; title: root.tr("Combined from"); count: String(root.sources.length); note: root.tr("Pick one to see only its share of this app.") }
            RankList {
                objectName: "wellbeingAppSources"
                width: parent.width
                opens: true
                rows: root.sources.map(source => ({id: source.raw_id, label: Sources.label(source, root.sources, text => root.tr(text)), app: {icon: source.icon_url, source_ids: [source.raw_id], id: source.raw_id}, value: root.sourceId === source.raw_id ? root.tr("Shown") : ""}))
                onOpened: row => root.sourceRequested(root.sourceId === row.id ? "" : row.id)
            }
        }
    }
}
