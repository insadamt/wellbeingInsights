// Reusable overview/app statistics; depends on normalized report fields and DMS metric cards.
import QtQuick
import qs.Common
import "Presentation.js" as Dates

Grid {
    id: root
    property var report: null
    property string selectedMetric: "screen_time"
    readonly property string metric: report?.metric ?? selectedMetric
    readonly property bool screenTime: metric === "screen_time"
    readonly property bool observed: !!report && (screenTime || report.current.observed_days > 0)
    property bool appMode: false
    property string period: "day"
    readonly property bool day: (report?.period ?? period) === "day"
    readonly property bool allTime: report?.period === "all"
    columns: width < 560 ? 1 : day ? (screenTime || appMode ? 2 : 1) : 3
    spacing: Theme.spacingS
    readonly property real tileWidth: (width - spacing * (columns - 1)) / columns
    readonly property real tileHeight: Math.max(total.implicitHeight, average.implicitHeight, peak.implicitHeight)
    MetricTile {
        id: total
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", root.appMode && root.screenTime ? "Total usage" : Dates.metricLabel(root.metric))
        iconName: root.screenTime ? "schedule" : root.metric === "openings" ? "open_in_new" : "swap_horiz"; prominent: true
        period: root.report?.period ?? root.period
        value: Dates.reportValue(root.report, "total")
        metric: root.metric
        delta: root.report?.total_delta; comparison: root.report?.comparison; omitComparison: root.allTime
    }
    MetricTile {
        visible: !root.appMode && root.screenTime
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", "Total app usage")
        iconName: "apps"
        period: root.report?.period ?? root.period
        value: root.report ? Dates.compactDuration(root.report.current.app_usage ?? 0) : "—"
        metric: root.metric
        delta: root.report?.app_usage_delta; comparison: root.report?.comparison; omitComparison: root.allTime
    }
    MetricTile {
        id: average
        visible: !root.day
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", "Daily average")
        iconName: "query_stats"
        period: root.report?.period ?? root.period
        value: Dates.reportValue(root.report, "average")
        metric: root.metric
        delta: root.report?.average_delta; comparison: root.report?.comparison; omitComparison: root.allTime
    }
    MetricTile {
        id: peak
        visible: !root.day
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", root.screenTime ? "Highest usage" : "Busiest day")
        iconName: "local_fire_department"; showDelta: false
        value: root.report?.current.peak ? Dates.measurement(root.report.current.peak.active, root.metric) : "—"
        detail: root.report?.current.peak?.date ?? "—"
    }
    MetricTile {
        visible: root.appMode
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", root.screenTime ? "Share of screen time" : root.metric === "openings" ? "Share of openings" : "Share of switches")
        iconName: "pie_chart"; showDelta: false
        value: root.observed ? Number(root.report.current.share ?? 0).toLocaleString(Qt.locale(), "f", 1) + "%" : "—"
    }
    MetricTile {
        visible: root.appMode && !root.day
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", "Active days")
        iconName: "event_available"; showDelta: false
        value: root.observed ? String(root.report.current.active_days) : "—"
    }
}
