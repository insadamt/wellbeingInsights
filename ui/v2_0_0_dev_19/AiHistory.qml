// Chart of one AI measure with its own picker; `offered` leaves out what a view does not report.
import QtQuick
import qs.Common
import "AiMeasures.js" as Measures

HistorySection {
    id: root
    property var report: null
    property string measure: "tokens"
    property var offered: Measures.MEASURES.map(item => item.id)
    property string menuName: "aiChartMetric"
    title: selection.kind === "day" ? tr("By hour") : tr("History")
    keys: (report?.chart ?? []).map(point => point.label || point.date)
    values: (report?.chart ?? []).map(point => point[measure] ?? null)
    ghost: (report?.ghost ?? []).map(point => point?.[measure] ?? null)
    trend: Measures.trend(report?.trend, measure)
    formatValue: value => Measures.format(value, measure)
    formatTick: value => Measures.tick(value, measure)
    controls: FilterMenu {
        menuName: root.menuName
        label: root.tr("Chart")
        filters: false
        options: Measures.MEASURES.filter(item => root.offered.includes(item.id)).map(item => ({value: item.id, label: root.tr(item.label)}))
        value: root.measure
        onChosen: value => root.measure = value
    }
}
