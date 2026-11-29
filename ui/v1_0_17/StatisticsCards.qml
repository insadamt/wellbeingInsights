// Reusable overview/app statistics; depends on normalized report fields and DMS metric cards.
import QtQuick
import qs.Common
import "Presentation.js" as Dates

Grid {
    id: root
    property var report: null
    property bool appMode: false
    property string period: "day"
    readonly property bool day: (report?.period ?? period) === "day"
    readonly property bool allTime: report?.period === "all"
    columns: width >= 560 ? (day ? 2 : 3) : 1
    spacing: Theme.spacingS
    readonly property real tileWidth: (width - spacing * (columns - 1)) / columns
    readonly property real tileHeight: Math.max(total.implicitHeight, average.implicitHeight, peak.implicitHeight)
    MetricTile {
        id: total
        width: root.tileWidth; height: root.tileHeight
        label: root.appMode ? I18n.trFor("wellbeingInsights", "Total usage") : I18n.trFor("wellbeingInsights", "Screen time")
        iconName: "schedule"; prominent: true
        period: root.report?.period ?? root.period
        value: root.report ? Dates.compactDuration(root.report.current.total) : "—"
        delta: root.report?.total_delta; comparison: root.report?.comparison; omitComparison: root.allTime
    }
    MetricTile {
        visible: !root.appMode
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", "Total app usage")
        iconName: "apps"
        period: root.report?.period ?? root.period
        value: root.report ? Dates.compactDuration(root.report.current.app_usage ?? 0) : "—"
        delta: root.report?.app_usage_delta; comparison: root.report?.comparison; omitComparison: root.allTime
    }
    MetricTile {
        id: average
        visible: !root.day
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", "Daily average")
        iconName: "query_stats"
        period: root.report?.period ?? root.period
        value: root.report ? Dates.compactDuration(root.report.current.average) : "—"
        delta: root.report?.average_delta; comparison: root.report?.comparison; omitComparison: root.allTime
    }
    MetricTile {
        id: peak
        visible: !root.day
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", "Highest usage")
        iconName: "local_fire_department"; showDelta: false
        value: root.report?.current.peak ? Dates.compactDuration(root.report.current.peak.active) : "—"
        detail: root.report?.current.peak?.date ?? "—"
    }
    MetricTile {
        visible: root.appMode
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", "Share of screen time")
        iconName: "pie_chart"; showDelta: false
        value: root.report ? Number(root.report.current.share ?? 0).toLocaleString(Qt.locale(), "f", 1) + "%" : "—"
    }
    MetricTile {
        visible: root.appMode && !root.day
        width: root.tileWidth; height: root.tileHeight
        label: I18n.trFor("wellbeingInsights", "Active days")
        iconName: "event_available"; showDelta: false
        value: root.report ? String(root.report.current.active_days) : "—"
    }
}
