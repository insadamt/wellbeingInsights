// Report page for sources measured in several units (pointing devices and screens): one leading figure, the chart of a
// chosen measure, whatever the source draws of its own, then the remaining figures as aligned pairs.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Comparison.js" as Comparison
import "Measure.js" as Measure
import "Readings.js" as Reading
import "Status.js" as Status

Page {
    id: root
    required property string operation
    // {id, label, unit, note?}; `lead` heads the page and `beside` stands next to it.
    property var measures: []
    property string lead: ""
    property var beside: []
    property var charted: measures.map(item => item.id)
    property string measure: lead
    property string deviceId: ""
    property var extraRequest: ({})
    property string source: ""
    property string status: ""
    property Component details: null
    property Component setup: null
    readonly property var report: query.report
    // Period of the figures on screen; the chosen one until something has arrived.
    readonly property var shownPeriod: query.answered ?? selection
    readonly property var metrics: report?.metrics ?? ({})
    readonly property string period: shownPeriod.kind
    readonly property bool fair: Comparison.hasPercent(report?.comparison_basis, period)
    readonly property var points: report?.timeline ?? []
    readonly property var charting: measureOf(measure)
    readonly property var remaining: measures.filter(item => item.id !== lead && !beside.includes(item.id) && !item.hidden)
    function tr(text) { return I18n.trFor(pluginId, text); }
    function measureOf(id) { return measures.find(item => item.id === id) ?? ({id: id, label: "", unit: ""}); }
    function figure(id) {
        const item = measureOf(id), entry = report?.delta?.[id];
        return {objectName: operation + "_" + id, label: tr(item.label), note: item.note ? tr(item.note) : "", value: Measure.format(metrics[id], item.unit),
            delta: metrics[id] === null || metrics[id] === undefined ? null : Measure.delta(entry), exact: Measure.difference(entry, item.unit)};
    }
    function showDevice(id) { deviceId = id; }
    function resetForOpening() { deviceId = ""; measure = lead; scroll.contentY = 0; }

    ReportQuery {
        id: query
        controller: root.controller
        live: root.live
        key: root.operation
        pace: 4000
        request: Object.assign({}, root.selection, root.extraRequest, {operation: root.operation, device: root.deviceId, metric: root.measure})
        onReportChanged: if (root.deviceId && report && !report.devices.some(device => device.id === root.deviceId)) root.deviceId = ""
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onArchiveChanged() { query.refresh(); }
        function onDevicesChanged() { query.refresh(); }
        function onPointingChanged() { if (root.source === "pointing") query.refresh(); }
        function onScreensChanged() { if (root.source === "screens") query.refresh(); }
    }

    DFlickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight + Theme.spacingL
        Column {
            id: body
            x: Theme.spacingM
            width: scroll.width - Theme.spacingM * 2
            spacing: Theme.spacingXL
            Notice {
                width: parent.width
                text: root.status === "tracking" ? "" : root.tr(Status.message(root.source, root.status))
                fault: Status.isFault(root.status)
                actionText: root.status === "disabled" ? root.tr("Resume") : root.source === "pointing" && Status.isFault(root.status) ? root.tr("Settings")
                    : root.status === "awaiting_provider" || root.status === "unavailable" ? root.tr("Enable") : ""
                busy: root.source === "screens" && (root.controller?.screenProviderBusy ?? false)
                onActivated: {
                    if (root.status === "disabled") root.controller.setKeyboardTracking(true);
                    else if (root.source === "pointing") root.pageRequested("settings");
                    else root.controller.enableScreenProvider();
                }
            }
            Headline {
                objectName: "digitalActivityPeripheralSummary"
                width: parent.width
                readonly property var leading: root.figure(root.lead)
                label: Comparison.heading(text => root.tr(text), leading.label, root.shownPeriod, root.today, root.firstDay, Qt.locale())
                note: leading.note
                value: leading.value
                number: root.metrics[root.lead] ?? 0
                loading: root.report === null
                period: root.period
                basis: root.report?.comparison_basis ?? null
                delta: leading.delta
                exact: leading.exact
                comparison: Comparison.phrase(text => root.tr(text), basis, root.period, leading.delta ? Measure.format(root.report?.previous?.[root.lead], root.measureOf(root.lead).unit) : "")
                stats: root.beside.map(id => root.figure(id))
            }
            HistorySection {
                objectName: root.operation + "Trend"
                width: parent.width
                visible: root.report !== null
                title: root.period === "day" ? root.tr("By hour") : root.tr("History")
                selection: root.shownPeriod
                today: root.today
                firstDay: root.firstDay
                scrollHost: scroll
                time: root.charting.unit === "time"
                keys: root.points.map(point => point.label)
                values: root.points.map(point => point.value)
                ghost: root.report?.ghost ?? []
                trend: Reading.trend(root.report?.trend, root.measure)
                formatValue: value => Measure.format(value, root.charting.unit)
                formatTick: value => Measure.tick(value, root.charting.unit)
                onOpened: next => root.selectionRequested(next)
                controls: FilterMenu {
                    menuName: root.operation + "Metric"
                    label: root.tr("Chart")
                    filters: false
                    options: root.charted.map(id => ({value: id, label: root.tr(root.measureOf(id).label)}))
                    value: root.measure
                    onChosen: value => root.measure = value
                }
            }
            Loader { width: parent.width; active: root.details !== null && root.report !== null; visible: active; sourceComponent: root.details }
            Column {
                width: parent.width
                spacing: Theme.spacingS
                visible: root.report !== null && root.remaining.length > 0
                SectionTitle { width: parent.width; title: root.tr("Details") }
                FigureTable { width: parent.width; fair: root.fair; figures: root.remaining.map(item => root.figure(item.id)) }
            }
            PatternSections {
                width: parent.width
                report: root.report
                year: Number((root.report?.current?.start ?? root.today).slice(0, 4))
                today: root.today
                firstDay: root.firstDay
                formatValue: value => Measure.format(value, root.charting.unit)
                onOpened: next => root.selectionRequested(next)
            }
        }
    }
}
