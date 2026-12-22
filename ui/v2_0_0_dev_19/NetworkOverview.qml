// Traffic of a period: total, both directions, speed now and at its peak, history, and the networks that carried it.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import "Comparison.js" as Comparison
import "NetworkFormatDecimal.js" as Bytes
import "Traffic.js" as Traffic

Column {
    id: root
    objectName: "networkOverviewDashboard"
    property var report: null
    property var selection: ({kind: "day"})
    property string today: ""
    property int firstDay: 1
    property var scrollHost: null
    readonly property var current: report?.current ?? ({})
    readonly property var change: Traffic.change(current, report?.delta_rx, report?.delta_tx)
    readonly property var rankings: report?.rankings ?? []
    readonly property real carried: Math.max(1, rankings.reduce((sum, row) => sum + (Traffic.of(row) ?? 0), 0))
    readonly property real most: Math.max(1, ...rankings.map(row => Traffic.of(row) ?? 0))
    signal historyRequested(string type, string identifier)
    signal allRequested()
    signal periodRequested(var selection)
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function speeds(label, down, up) {
        const known = down !== null && down !== undefined;
        return {label: label, value: known ? "↓ " + Bytes.bytes(down, true) : "—", detail: known ? "↑ " + Bytes.bytes(up, true) : ""};
    }

    Headline {
        objectName: "networkTrafficSummary"
        width: parent.width
        label: Comparison.heading(text => root.tr(text), root.tr("Data"), root.selection, root.today, root.firstDay, Qt.locale())
        value: Bytes.bytes(Traffic.of(root.current))
        number: Traffic.of(root.current) ?? 0
        loading: root.report === null
        period: root.selection.kind
        basis: root.report?.comparison_basis ?? null
        delta: root.change
        exact: Bytes.change(root.change)
        comparison: root.change ? Comparison.phrase(text => root.tr(text), basis, root.selection.kind, Bytes.bytes(Traffic.of(root.current) - root.change.seconds)) : ""
        stats: [
            {label: root.tr("Received"), value: Bytes.bytes(root.current.rx), delta: root.report?.delta_rx ?? null, exact: Bytes.change(root.report?.delta_rx)},
            {label: root.tr("Sent"), value: Bytes.bytes(root.current.tx), delta: root.report?.delta_tx ?? null, exact: Bytes.change(root.report?.delta_tx)},
            root.speeds(root.tr("Now"), root.report?.live?.[0], root.report?.live?.[1]),
            root.speeds(root.tr("Fastest"), root.current.peak_rx, root.current.peak_tx)
        ]
    }
    TrafficHistory {
        width: parent.width
        visible: root.report !== null
        report: root.report
        selection: root.selection
        today: root.today
        firstDay: root.firstDay
        scrollHost: root.scrollHost
        onOpened: next => root.periodRequested(next)
    }
    Column {
        width: parent.width
        visible: root.report !== null
        spacing: Theme.spacingXS
        SectionTitle {
            width: parent.width
            title: root.tr("Networks")
            note: root.tr("Wi-Fi traffic by network. Cable traffic counts in the total only.")
            LinkButton { text: root.tr("All networks"); onClicked: root.allRequested() }
        }
        DataTable {
            objectName: "networkRanking"
            width: parent.width
            opens: true
            limit: 6
            columns: [{label: root.tr("Network")}, {label: root.tr("Received"), width: 5.5, priority: 2}, {label: root.tr("Sent"), width: 5.5, priority: 3}, {label: root.tr("Total"), width: 5.5, priority: 0}, {label: root.tr("Share"), width: 3.6, priority: 1}]
            rows: root.rankings.map(row => {
                const total = Traffic.of(row);
                return {id: row.id, type: row.type, objectName: "networkRankingRow", icon: row.icon, bar: total / root.most,
                    cells: [row.name, {text: Bytes.bytes(row.rx), value: row.rx}, {text: Bytes.bytes(row.tx), value: row.tx}, {text: Bytes.bytes(total), value: total}, {text: Math.round(total / root.carried * 100) + "%", value: total, dim: true}]};
            })
            onRowClicked: row => root.historyRequested(row.type, row.id)
        }
        EmptyState { width: parent.width; visible: root.rankings.length === 0; iconName: "wifi_off"; text: root.tr("No Wi-Fi traffic recorded in this period") }
    }
    PatternSections {
        width: parent.width
        report: root.report
        year: Number((root.current.start ?? root.today).slice(0, 4))
        today: root.today
        firstDay: root.firstDay
        formatValue: value => Bytes.bytes(value)
        onOpened: next => root.periodRequested(next)
    }
}
