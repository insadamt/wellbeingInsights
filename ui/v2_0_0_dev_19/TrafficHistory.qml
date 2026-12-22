// Traffic chart of the whole machine or one interface, as the sum or one direction.
import QtQuick
import qs.Common
import "NetworkFormatDecimal.js" as Bytes
import "Traffic.js" as Traffic

HistorySection {
    id: root
    objectName: "networkTrafficHistory"
    property var report: null
    property string part: "all"
    title: selection.kind === "day" ? tr("By hour") : tr("History")
    keys: (report?.chart ?? []).map(point => point.label || point.date)
    values: (report?.chart ?? []).map(point => Traffic.of(point, part))
    ghost: (report?.ghost ?? []).map(point => Traffic.of(point, part))
    trend: Traffic.trend(report?.trend, part)
    formatValue: value => Bytes.bytes(value)
    formatTick: value => Traffic.tick(value)
    controls: SegmentedControl {
        objectName: "networkChartDirection"
        segmentPadding: Theme.spacingS + 2
        options: [{value: "all", label: root.tr("All")}, {value: "rx", label: root.tr("Received")}, {value: "tx", label: root.tr("Sent")}]
        value: root.part
        onChosen: value => root.part = value
    }
}
