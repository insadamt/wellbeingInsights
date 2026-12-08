// Shares period navigation, device selection, comparisons, and history across peripheral reports.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates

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

        Row {
            width: parent.width
            spacing: Theme.spacingS
            DIcon {
                id: pageIcon
                visible: root.titleIcon !== ""
                name: root.titleIcon
                size: Theme.iconSizeMedium
                anchors.verticalCenter: parent.verticalCenter
            }
            StyledText {
                width: parent.width - (pageIcon.visible ? pageIcon.width + parent.spacing : 0)
                text: root.title
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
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
        }

        Flow {
            width: parent.width
            spacing: Theme.spacingS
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
            }
            Loader { sourceComponent: root.selector; active: root.selector !== null }
        }

        StyledText {
            width: parent.width
            visible: root.message !== ""
            text: root.message
            wrapMode: Text.WordWrap
            color: Theme.surfaceVariantText
        }

        Loader { width: parent.width; active: root.setup !== null && root.live; sourceComponent: root.setup }

        DCard {
            objectName: "digitalActivityPeripheralSummary"
            visible: Object.values(root.report?.metrics ?? {}).some(value => value != null)
            width: parent.width
            implicitHeight: summaryStack.implicitHeight + 2 * pad
            pad: root.groupedSummary ? Theme.spacingM : 0
            color: root.groupedSummary ? Theme.surfaceContainerHigh : "transparent"
            border.width: root.groupedSummary ? Theme.outlineWidth : 0
            border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)

            Column {
                id: summaryStack
                width: parent.width
                spacing: Theme.spacingM

                Row {
                    visible: root.namedSummary
                    width: parent.width
                    spacing: Theme.spacingS
                    DIcon { name: "bar_chart"; size: Theme.iconSizeSmall; color: Theme.surfaceVariantText }
                    StyledText { text: root.summaryTitle; font.weight: Theme.fontWeightMedium }
                }

                component StatGrid: Grid {
                    required property var entries
                    width: parent.width
                    spacing: Theme.spacingM
                    columns: root.namedSummary ? (width >= 710 ? 4 : width >= 500 ? 3 : width >= 230 ? 2 : 1)
                        : root.groupedSummary ? (width >= 605 ? 4 : width >= 240 ? 2 : 1)
                        : (width >= 720 ? 4 : width >= 520 ? 3 : width >= 285 ? 2 : 1)
                    Repeater {
                        model: entries
                        MetricTile {
                            id: tile
                            required property var modelData
                            width: Math.max(0, (parent.width - (parent.columns - 1) * parent.spacing) / parent.columns)
                            grouped: root.groupedSummary && !root.namedSummary
                            valueFirst: root.namedSummary
                            pad: root.namedSummary ? Theme.spacingS : grouped ? 0 : Theme.spacingM
                            label: root.tr(modelData.label)
                            iconName: modelData.icon
                            value: root.format(root.report?.metrics?.[modelData.id], modelData.unit)
                            neutralDelta: !root.groupedSummary
                            changeText: root.changeText(modelData.id, modelData.unit)
                            delta: {
                                const entry = root.report?.delta?.[modelData.id];
                                return entry ? {seconds: entry.value, percent: entry.percent} : null;
                            }
                            period: root.selection.kind
                            missingComparisonText: root.tr(root.groupedSummary ? "No baseline" : "No comparison")
                            omitComparison: period === "all" || (root.groupedSummary
                                ? root.report?.metrics?.[modelData.id] == null : !delta)
                        }
                    }
                }

                StatGrid {
                    entries: root.groupedSummary && !root.namedSummary ? root.summary.slice(0, 4) : root.summary
                }
                Rectangle {
                    visible: root.groupedSummary && !root.namedSummary
                    width: parent.width; height: Theme.outlineWidth
                    color: Theme.withAlpha(Theme.outline, 0.24)
                }
                DButton {
                    objectName: "digitalActivitySupportingPointingStats"
                    visible: root.groupedSummary && !root.namedSummary
                    variant: "text"
                    buttonHeight: Theme.buttonHeightXS
                    iconName: root.supportingStatsOpen ? "expand_less" : "expand_more"
                    text: root.tr(root.supportingStatsOpen ? "Fewer stats" : "More stats")
                    onClicked: root.supportingStatsOpen = !root.supportingStatsOpen
                }
                StatGrid {
                    visible: root.groupedSummary && !root.namedSummary && root.supportingStatsOpen
                    entries: root.groupedSummary ? root.summary.slice(4) : []
                }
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

        TrendMetric {
            visible: !root.groupedSummary
            width: parent.width
        }

        KeyboardTrend {
            objectName: root.operation + "Trend"
            width: parent.width
            headerAction: root.groupedSummary ? metricAction : null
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
