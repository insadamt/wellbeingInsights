// Wellbeing summary band: maps a screen-time, openings or switches report onto the shared SummaryBand.
import QtQuick
import qs.Common
import "Presentation.js" as Dates
import "Comparison.js" as Comparison

SummaryBand {
    id: root
    property var report: null
    property string selectedMetric: "screen_time"
    readonly property string reportMetric: report?.metric ?? selectedMetric
    readonly property bool screenTime: reportMetric === "screen_time"
    readonly property var current: report?.current ?? null
    readonly property string reportPeriod: report?.period ?? period
    function tr(text) { return I18n.trFor(pluginId, text); }
    function measure(value) { return value === null || value === undefined ? "—" : Dates.measurement(value, reportMetric); }

    objectName: "wellbeingOverviewSummary"
    metric: reportMetric
    period: reportPeriod
    basis: report?.comparison_basis ?? null
    leadLabel: tr(Dates.metricLabel(reportMetric))
    leadIcon: screenTime ? "schedule" : reportMetric === "openings" ? "open_in_new" : "swap_horiz"
    leadValue: Dates.reportValue(report, "total")
    leadDelta: report?.comparison?.available ? report?.total_delta ?? null : null
    comparisonText: {
        const previous = report?.previous?.total;
        if (!report?.comparison?.available || previous === undefined || previous === null) return "";
        return Comparison.phrase(text => root.tr(text), basis, reportPeriod, measure(previous));
    }
    trend: (report?.trend ?? []).map(entry => ({start: entry.start, end: entry.end, observed: entry.observed,
        value: entry.values?.[reportMetric] ?? entry.values?.total ?? 0}))
    formatTrendValue: value => measure(value)
    metrics: {
        const rows = [];
        if (screenTime) rows.push({label: tr("App usage"), value: current ? Dates.compactDuration(current.app_usage ?? 0) : "—",
            delta: report?.comparison?.available ? report?.app_usage_delta ?? null : null});
        if (reportPeriod === "day") {
            rows.push({label: tr("Apps used"), value: report ? String(report.apps_total ?? 0) : "—", detail: " "});
            return rows;
        }
        rows.push({label: tr("Daily average"), value: Dates.reportValue(report, "average"),
            delta: report?.comparison?.available ? report?.average_delta ?? null : null});
        rows.push({label: screenTime ? tr("Highest day") : tr("Busiest day"),
            value: current?.peak ? measure(current.peak.active) : "—",
            detail: current?.peak?.date ? Dates.periodLabel({start: current.peak.date, end: current.peak.date}, "day", Qt.locale()) : " "});
        if (current?.calendar_days)
            rows.push({label: tr("Active days"), value: String(current.active_days ?? 0) + " / " + current.calendar_days, detail: " "});
        return rows;
    }
}
