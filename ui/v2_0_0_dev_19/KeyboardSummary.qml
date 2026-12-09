// Keyboard summary band: total presses or repeats, its paced comparison, seven-period trend and peak/average figures.
import QtQuick
import qs.Common
import "Presentation.js" as Dates
import "Comparison.js" as Comparison

SummaryBand {
    id: root
    property var report: null
    property string keyboardMetric: "presses"
    property string metricLabel: ""
    property bool measured: false
    readonly property bool daily: period === "day"
    readonly property var timeline: (report?.timeline ?? []).filter(point => point.value !== null && point.value !== undefined)
    readonly property var busiest: timeline.reduce((best, point) => !best || point.value > best.value ? point : best, null)
    function tr(text) { return I18n.trFor(pluginId, text); }
    function number(value) { return value === null || value === undefined ? "—" : Number(value).toLocaleString(Qt.locale(), "f", 0); }
    function busiestLabel() {
        if (!busiest) return " ";
        if (daily) return tr("at %1").arg(busiest.label);
        return busiest.label.length === 10 ? Dates.periodLabel({start: busiest.label, end: busiest.label}, "day", Qt.locale()) : busiest.label;
    }

    basis: report?.comparison_basis ?? null
    metric: "openings"
    leadLabel: metricLabel
    leadIcon: "keyboard"
    leadValue: number(report?.current?.total)
    leadDelta: measured && report?.delta ? {seconds: report.delta.value, percent: report.delta.percent} : null
    comparisonText: measured && report?.previous?.total !== undefined && report?.delta?.value !== null && report?.delta?.value !== undefined
        ? Comparison.phrase(text => root.tr(text), basis, period, number(report.previous.total)) : ""
    trend: (report?.trend ?? []).map(entry => ({start: entry.start, end: entry.end, observed: entry.observed,
        value: entry.values?.[keyboardMetric] ?? entry.values?.total ?? 0}))
    formatTrendValue: value => number(value)
    metrics: daily ? [
        {label: tr("Busiest hour"), value: busiest ? number(busiest.value) : "—", detail: busiestLabel()},
        {label: tr("Active hours"), value: measured ? String(timeline.filter(point => point.value > 0).length) : "—", detail: " "}
    ] : [
        {label: tr("Daily average"), value: number(report?.current?.average), detail: " ", objectName: "digitalActivityKeyboardAverage"},
        {label: tr("Busiest day"), value: busiest ? number(busiest.value) : "—", detail: busiestLabel()},
        {label: tr("Observed days"), value: number(report?.current?.observed_days), detail: " "}
    ]
}
