// Key presses or repeats of a period: the reading, its history, the keyboard as a map, and when in the week it happens.
// Depends on keyboard_query and the collector state.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Buckets.js" as Buckets
import "Comparison.js" as Comparison
import "Readings.js" as Reading
import "Measure.js" as Measure
import "Status.js" as Status

Page {
    id: root
    objectName: "digitalActivityKeyboard"
    property string measure: "presses"
    property string deviceId: ""
    readonly property var report: query.report
    // Period of the figures on screen; the chosen one until something has arrived.
    readonly property var shownPeriod: query.answered ?? selection
    readonly property var current: report?.current ?? null
    readonly property string period: shownPeriod.kind
    readonly property string status: controller?.keyboardState ?? "unavailable"
    readonly property bool measured: (current?.observed_days ?? 0) > 0
    readonly property var points: report?.timeline ?? []
    readonly property var busiest: Reading.highest(points)
    readonly property string busiestKey: heatmap.topKeys[0]?.legend ?? ""
    readonly property string measureLabel: measure === "repeats" ? tr("Key repeats") : tr("Key presses")
    function tr(text) { return I18n.trFor(pluginId, text); }
    function showDevice(id) { deviceId = "device:" + id; }
    function resetForOpening() { deviceId = ""; scroll.contentY = 0; }

    filters: Component {
        Row {
            spacing: Theme.spacingS
            FilterMenu {
                menuName: "digitalActivityKeyboardDevice"
                label: root.tr("Keyboard")
                visible: options.length > 2
                options: [{value: "", label: root.tr("All keyboards")}].concat((root.report?.devices ?? []).map(device => ({value: device.id, label: device.name})))
                value: root.deviceId
                onChosen: value => root.deviceId = value
            }
            FilterMenu {
                menuName: "keyboardMetricSelector"
                label: root.tr("Measure")
                filters: false
                options: [{value: "presses", label: root.tr("Key presses")}, {value: "repeats", label: root.tr("Key repeats")}]
                value: root.measure
                onChosen: value => root.measure = value
            }
        }
    }
    ReportQuery {
        id: query
        controller: root.controller
        live: root.live
        key: "keyboardReport"
        pace: 4000
        request: Object.assign({}, root.selection, {operation: "keyboard_query", registered_only: true, device: root.deviceId, keyboard_metric: root.measure})
        // A device removed elsewhere must not leave the page filtered by something that no longer exists.
        onReportChanged: if (root.deviceId && report && !report.devices.some(device => device.id === root.deviceId)) root.deviceId = ""
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onKeyboardChanged() { query.refresh(); }
        function onDevicesChanged() { query.refresh(); }
        function onArchiveChanged() { query.refresh(); }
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
                text: root.status === "tracking" ? "" : root.tr(Status.message("keyboard", root.status))
                fault: Status.isFault(root.status)
                actionText: root.status === "disabled" ? root.tr("Resume") : root.status === "setup_required" || root.status === "incompatible" ? root.tr("Set up") : Status.isFault(root.status) ? root.tr("Try again") : ""
                onActivated: {
                    if (root.status === "disabled") root.controller.setKeyboardTracking(true);
                    else if (root.status === "setup_required" || root.status === "incompatible") root.pageRequested("settings");
                    else root.controller.retryKeyboard();
                }
            }
            Headline {
                objectName: "digitalActivityKeyboardSummary"
                width: parent.width
                label: Comparison.heading(text => root.tr(text), root.measureLabel, root.shownPeriod, root.today, root.firstDay, Qt.locale())
                value: Measure.format(root.current?.total)
                number: root.current?.total ?? 0
                loading: root.report === null
                period: root.period
                basis: root.report?.comparison_basis ?? null
                delta: Measure.delta(root.report?.delta)
                exact: Measure.difference(root.report?.delta)
                comparison: root.report?.delta ? Comparison.phrase(text => root.tr(text), basis, root.period, Measure.format(root.report.previous?.total)) : ""
                stats: root.period === "day" ? [
                    {label: root.tr("Busiest hour"), value: root.busiest?.label ?? "—", detail: root.busiest ? Measure.format(root.busiest.value) : ""},
                    {label: root.tr("Active hours"), value: root.measured ? String(root.points.filter(point => point.value > 0).length) : "—"},
                    {label: root.tr("Busiest key"), value: root.busiestKey || "—", detail: root.busiestKey ? Measure.format(heatmap.topKeys[0].count) : ""}
                ] : [
                    {objectName: "digitalActivityKeyboardAverage", label: root.tr("Daily average"), value: Measure.format(root.current?.average), detail: root.tr("per recorded day")},
                    {label: root.busiest && Buckets.unitOf(root.busiest.label) === "month" ? root.tr("Busiest month") : root.tr("Busiest day"), value: root.busiest ? Measure.format(root.busiest.value) : "—", detail: root.busiest ? Buckets.title(root.busiest.label, Qt.locale()) : ""},
                    {label: root.tr("Recorded days"), value: Measure.format(root.current?.observed_days)},
                    {label: root.tr("Busiest key"), value: root.busiestKey || "—", detail: root.busiestKey ? Measure.format(heatmap.topKeys[0].count) : ""}
                ]
            }
            HistorySection {
                objectName: "digitalActivityKeyboardTrend"
                width: parent.width
                visible: root.report !== null
                title: root.period === "day" ? root.tr("By hour") : root.tr("History")
                selection: root.shownPeriod
                today: root.today
                firstDay: root.firstDay
                scrollHost: scroll
                keys: root.points.map(point => point.label)
                values: root.points.map(point => point.value)
                ghost: root.report?.ghost ?? []
                trend: Reading.trend(root.report?.trend, root.measure)
                formatValue: value => Measure.format(value)
                formatTick: value => Measure.tick(value)
                onOpened: next => root.selectionRequested(next)
            }
            KeyboardHeatmap { id: heatmap; width: parent.width; counts: root.current?.counts ?? ({}); observed: root.measured; repeats: root.measure === "repeats" }
            PatternSections {
                width: parent.width
                report: root.report
                year: Number((root.current?.start ?? root.today).slice(0, 4))
                today: root.today
                firstDay: root.firstDay
                formatValue: value => Measure.format(value)
                onOpened: next => root.selectionRequested(next)
            }
        }
    }
}
