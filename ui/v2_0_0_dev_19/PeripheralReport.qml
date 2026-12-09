// Shared Pointing/Screens report: page title, period toolbar with device filters, summary band, chart and details.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "Comparison.js" as Comparison

ActivityFormScroll {
    id: root
    required property string operation
    required property string title
    property var controller: null
    property bool live: false
    property string deviceId: ""
    property string allDevices: ""
    property string metric: ""
    property string message: ""
    property var summary: []
    property bool groupedSummary: false
    property string summaryTitle: ""
    property string titleIcon: ""
    readonly property bool namedSummary: summaryTitle !== ""
    property bool supportingStatsOpen: false
    property var chartMetrics: summary
    property var deviceOptions: devices
    property var queryOptions: ({})
    property Component selector
    property Component details
    property Component setup
    property var report: null
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property string today: controller?.currentDate || Dates.dateKey(new Date())
    property string previousToday: ""
    property string token: ""
    property int serial: 0
    readonly property var devices: report?.devices ?? []
    readonly property string metricUnit: chartMetrics.find(item => item.id === metric)?.unit ?? ""
    contentHeight: body.height + Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    function format(value, unit) {
        if (value === null || value === undefined) return tr("Unavailable");
        if (unit === "time") return Dates.duration(value);
        const decimals = unit === "m" ? 3 : unit === "steps" || unit === "rate" ? 1 : 0;
        const display = Number(value).toLocaleString(Qt.locale(), "f", decimals);
        if (unit === "m" || unit === "px") return display + " " + unit;
        return display;
    }

    function refresh() {
        if (!live || !controller) return;
        token = operation + ":" + Date.now() + ":" + (++serial);
        controller.requestOperation(Object.assign({}, selection, queryOptions, {
            operation: operation, device: deviceId, metric: metric, request_token: token
        }), operation);
    }

    function handleEscape() {
        if (!period.editorOpen) return false;
        period.cancelEditor();
        return true;
    }

    function changeText(key, unit) {
        const diff = report?.delta?.[key]?.value;
        return diff === undefined ? "" : (diff > 0 ? "+" : diff < 0 ? "−" : "") + format(Math.abs(diff), unit);
    }

    onLiveChanged: if (live) refresh()
    onControllerChanged: refresh()
    onDeviceIdChanged: refresh()
    onMetricChanged: refresh()
    onQueryOptionsChanged: refresh()
    onTodayChanged: {
        if (previousToday && selection?.kind === "day" && selection.anchor === previousToday)
            selection = {kind: "day", anchor: today};
        previousToday = today;
        refresh();
    }

    Component.onCompleted: previousToday = today

    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onArchiveChanged() { root.refresh(); }
        function onDevicesChanged() { if (root.operation === "pointing_query") root.refresh(); }
        function onPointingChanged() { if (root.operation === "pointing_query") root.refresh(); }
        function onScreensChanged() { if (root.operation === "screen_query") root.refresh(); }
        function onResultsChanged() {
            const next = root.controller?.results[root.operation];
            if (!root.live || next?.request_token !== root.token) return;
            root.report = next;
            if (root.deviceId && !next.devices.some(device => device.id === root.deviceId))
                root.deviceId = "";
        }
    }

    Column {
        id: body
        width: Math.min(root.width - Theme.spacingM, Theme.fontSizeMedium * 69)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spacingM

        PageTitle {
            width: parent.width
            title: root.title
            iconName: root.titleIcon
        }

        PeriodNavigation {
            id: period
            width: parent.width
            selection: root.selection
            report: root.report
            today: root.today
            firstDay: root.controller?.firstDayOfWeek ?? 1
            live: root.live
            compactSelector: true
            onSelectionRequested: selected => { root.selection = selected; root.refresh(); }
            filters: [
                DDropdown {
                    objectName: root.operation + "Device"
                    width: Math.min(body.width, 230)
                    dropdownWidth: width
                    text: ""
                    emptyText: root.allDevices
                    enableFuzzySearch: root.deviceOptions.length > 6
                    focusPolicy: Qt.StrongFocus
                    optionValues: ["", ...root.deviceOptions.map(device => device.id)]
                    options: [root.allDevices, ...root.deviceOptions.map(device =>
                        device.status === "disconnected" ? root.tr("%1 (disconnected)").arg(device.name)
                        : device.status === "unavailable" ? root.tr("%1 (status unavailable)").arg(device.name) : device.name)]
                    currentValue: root.deviceId
                    onValueChanged: value => root.deviceId = value
                },
                Loader { sourceComponent: root.selector; active: root.selector !== null; visible: active }
            ]
        }

        StyledText {
            width: parent.width
            visible: root.message !== ""
            text: root.message
            wrapMode: Text.WordWrap
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
        }

        Loader { width: parent.width; active: root.setup !== null && root.live; sourceComponent: root.setup }

        SummaryBand {
            id: summaryBand
            objectName: "digitalActivityPeripheralSummary"
            readonly property var lead: root.summary[0] ?? null
            readonly property var extra: root.summary.slice(1)
            function deltaFor(key) {
                const entry = root.report?.delta?.[key];
                return entry && root.report?.metrics?.[key] != null ? {seconds: entry.value, percent: entry.percent} : null;
            }
            visible: Object.values(root.report?.metrics ?? {}).some(value => value != null)
            width: parent.width
            metric: "openings"
            period: root.selection.kind
            basis: root.report?.comparison_basis ?? null
            leadLabel: lead ? root.tr(lead.label) : ""
            leadIcon: lead?.icon ?? ""
            leadValue: lead ? root.format(root.report?.metrics?.[lead.id], lead.unit) : "—"
            leadDelta: lead ? deltaFor(lead.id) : null
            leadChangeText: lead ? root.changeText(lead.id, lead.unit) : ""
            missingComparisonText: lead && root.report?.metrics?.[lead.id] != null ? root.tr("No baseline") : ""
            comparisonText: {
                const previous = lead ? root.report?.previous?.[lead.id] : undefined;
                if (!leadDelta || previous === undefined || previous === null) return "";
                return Comparison.phrase(text => root.tr(text), summaryBand.basis, root.selection.kind, root.format(previous, lead.unit));
            }
            trend: lead ? (root.report?.trend ?? []).map(entry => ({start: entry.start, end: entry.end, observed: entry.observed,
                value: entry.values?.[lead.id] ?? 0})) : []
            formatTrendValue: value => root.format(value, lead?.unit ?? "")
            metrics: (root.supportingStatsOpen ? extra : extra.slice(0, 3)).map(item => ({
                label: root.tr(item.label), value: root.format(root.report?.metrics?.[item.id], item.unit),
                delta: deltaFor(item.id), changeText: root.changeText(item.id, item.unit),
                detail: root.report?.metrics?.[item.id] == null ? " " : ""}))
            footer: extra.length > 3 ? moreStats : null
        }
        Component {
            id: moreStats
            DButton {
                objectName: "digitalActivitySupportingPointingStats"
                variant: "text"
                buttonHeight: Theme.buttonHeightXS
                iconName: root.supportingStatsOpen ? "expand_less" : "expand_more"
                text: root.tr(root.supportingStatsOpen ? "Fewer stats" : "More stats")
                onClicked: root.supportingStatsOpen = !root.supportingStatsOpen
            }
        }

        component TrendMetric: DDropdown {
            objectName: root.operation + "Metric"
            text: root.tr("Chart metric")
            focusPolicy: Qt.StrongFocus
            options: root.chartMetrics.map(item => root.tr(item.label))
            optionValues: root.chartMetrics.map(item => item.id)
            currentValue: root.metric
            onValueChanged: value => root.metric = value
        }

        KeyboardTrend {
            objectName: root.operation + "Trend"
            width: parent.width
            headerAction: metricAction
            showMetricSubtitle: root.namedSummary
            metricLabel: root.tr(root.chartMetrics.find(item => item.id === root.metric)?.label ?? "")
            points: root.report?.timeline ?? []
            hourly: root.selection.kind === "day"
            emptyText: root.tr("No activity recorded for this period")
            minimumPeak: root.metricUnit === "m" ? 0.001 : 1
            displayValue: value => root.format(value, root.metricUnit)
        }

        Component {
            id: metricAction
            TrendMetric { text: ""; dropdownWidth: width }
        }
        Loader { width: parent.width; sourceComponent: root.details; active: root.details !== null }
    }
}
