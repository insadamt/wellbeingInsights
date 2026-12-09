// Scoped keyboard reports: page title, period toolbar with device and metric filters, summary band, hourly/daily trend and heatmap.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates

Item {
    id: root
    objectName: "digitalActivityKeyboard"
    property var controller: null
    property bool live: false
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property string keyboardMetric: "presses"
    readonly property var metricValues: ["presses", "repeats"]
    readonly property var metricLabels: [
        I18n.trFor("wellbeingInsights", "Key presses"),
        I18n.trFor("wellbeingInsights", "Key repeats")
    ]
    property string deviceId: ""
    property string token: ""
    property var report: null
    property var catalog: []
    property string today: controller?.currentDate || Dates.dateKey(new Date())
    readonly property string status: controller?.keyboardState ?? "unavailable"
    readonly property bool measured: (report?.current?.observed_days ?? 0) > 0
    readonly property var devices: catalog.map(item => {
        const label = item.status === "disconnected" ? I18n.trFor("wellbeingInsights", "%1 (disconnected)").arg(item.name)
            : item.status === "unavailable" ? I18n.trFor("wellbeingInsights", "%1 (status unavailable)").arg(item.name) : item.name;
        return Object.assign({}, item, {label: label});
    })
    readonly property var collectorMessages: ({
        connecting: "Connecting to keyboard collector…",
        setup_required: "Keyboard collector setup required",
        permission_denied: "Keyboard collector access denied",
        incompatible: "Keyboard collector needs an update",
        no_keyboard: "No keyboard connected",
        disabled: "Keyboard tracking paused",
        suspended: "Keyboard tracking suspended",
        session_unavailable: "Keyboard tracking requires a local graphical session",
        archive_error: "Keyboard counts could not be saved",
        unavailable: "Keyboard collector unavailable"
    })

    onLiveChanged: if (live) refresh(); else { token = ""; period.cancelEditor(); }
    onControllerChanged: refresh()
    property string previousToday: ""
    onTodayChanged: {
        if (previousToday && selection.kind === "day" && selection.anchor === previousToday)
            selection = {kind: "day", anchor: today};
        previousToday = today;
        refresh();
    }
    Component.onCompleted: previousToday = today
    function refresh() {
        if (!live || !controller) return;
        token = "keyboard:" + Date.now() + ":" + (++requestSerial);
        controller.requestOperation(Object.assign({}, selection, {operation: "keyboard_query", registered_only: true, device: deviceId, keyboard_metric: keyboardMetric, request_token: token}), "keyboardReport");
    }
    property int requestSerial: 0

    function accept() {
        const next = controller?.results.keyboardReport;
        if (!live || !token || next?.request_token !== token) return;
        catalog = next.devices;
        if (deviceId && !catalog.some(item => item.id === deviceId)) {
            deviceId = "";
            refresh();
        } else {
            report = next;
        }
    }
    function handleEscape() {
        if (period.editorOpen) { period.cancelEditor(); return true; }
        return false;
    }
    function number(value, decimals = 0) {
        return value === null || value === undefined ? "—" : Number(value).toLocaleString(Qt.locale(), "f", decimals);
    }
    function statusAction() {
        if (status === "disabled") controller?.setKeyboardTracking(true);
        else controller?.retryKeyboard();
    }

    Connections {
        target: root.controller
        function onResultsChanged() { root.accept(); }
        function onKeyboardChanged() { root.refresh(); }
        function onDevicesChanged() { root.refresh(); }
        function onDeviceSessionChanged() { root.refresh(); }
        function onArchiveChanged() { if (!root.controller?.results.keyboardReport) root.refresh(); }
    }

    DFlickable {
        id: reportScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.implicitHeight
        clip: true

        Column {
            id: body
            width: parent.width
            spacing: Theme.spacingM

            PageTitle {
                objectName: "digitalActivityKeyboardToolbar"
                width: parent.width
                title: I18n.trFor("wellbeingInsights", "Keyboard")
            }
            DDropdown {
                id: selector
                showTrigger: false
                popupAnchorItem: selectorTrigger
                focusReturnTarget: selectorTrigger
                dropdownWidth: Math.max(Theme.fontSizeMedium * 16, Math.ceil(selectorTrigger.width))
                showLabel: false
                options: [I18n.trFor("wellbeingInsights", "All keyboards"), ...root.devices.map(item => item.label)]
                optionValues: ["", ...root.devices.map(item => item.id)]
                currentValue: root.deviceId
                onValueChanged: value => {
                    if (value === root.deviceId) return;
                    root.deviceId = value;
                    root.refresh();
                }
            }
            DDropdown {
                id: metricSelector
                objectName: "keyboardMetricSelector"
                visible: false
                options: root.metricLabels
                optionValues: root.metricValues
                currentValue: root.keyboardMetric
                onValueChanged: value => {
                    if (value === root.keyboardMetric) return;
                    root.keyboardMetric = value;
                    root.report = null;
                    root.refresh();
                }
            }

            Rectangle {
                id: statusCard
                width: parent.width
                visible: root.status !== "tracking"
                readonly property bool actionable: ["disabled", "permission_denied", "setup_required", "incompatible", "unavailable", "session_unavailable"].includes(root.status)
                readonly property bool isError: ["permission_denied", "setup_required", "incompatible", "archive_error"].includes(root.status)
                implicitHeight: statusRow.implicitHeight + Theme.spacingS * 2
                radius: Theme.cornerRadius
                color: isError ? Theme.withAlpha(Theme.error, 0.12) : Theme.withAlpha(Theme.outline, 0.12)
                border.width: Theme.outlineWidth
                border.color: isError ? Theme.withAlpha(Theme.error, 0.35) : Theme.withAlpha(Theme.outline, 0.25)
                Flow {
                    id: statusRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Theme.spacingM
                    spacing: Theme.spacingS
                    Row {
                        id: statusCopy
                        width: Math.max(0, statusRow.width - (retry.visible && statusRow.width >= Theme.fontSizeMedium * 30 ? retry.width + statusRow.spacing : 0))
                        spacing: Theme.spacingS
                        DIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: statusCard.isError ? "warning" : "info"
                            size: Theme.iconSizeSmall
                            color: statusCard.isError ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.62)
                        }
                        StyledText {
                            width: Math.max(0, statusCopy.width - Theme.iconSizeSmall - statusCopy.spacing)
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.trFor("wellbeingInsights", root.collectorMessages[root.status] ?? "Keyboard collector unavailable")
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.Wrap
                        }
                    }
                    DButton {
                        id: retry
                        visible: statusCard.actionable
                        maximumWidth: statusRow.width
                        buttonHeight: Theme.buttonHeightXS
                        variant: "tonal"
                        text: root.status === "disabled" ? I18n.trFor("wellbeingInsights", "Enable") : I18n.trFor("wellbeingInsights", "Retry")
                        onClicked: root.statusAction()
                    }
                }
            }

            PeriodNavigation {
                id: period
                width: parent.width
                live: root.live
                selection: root.selection
                compactSelector: true
                singleRowMinimum: 610
                periodControlsWidth: 350
                report: root.report
                today: root.today
                firstDay: root.controller?.firstDayOfWeek ?? 1
                onSelectionRequested: next => { root.selection = next; root.refresh(); }
                filters: [
                    DButton {
                        id: selectorTrigger
                        objectName: "digitalActivityKeyboardDeviceSelector"
                        width: Math.min(Theme.fontSizeMedium * 18, period.width - Theme.spacingM)
                        maximumWidth: width
                        tooltipText: text
                        text: root.devices.find(item => item.id === root.deviceId)?.label
                            ?? I18n.trFor("wellbeingInsights", "All keyboards")
                        Accessible.name: I18n.trFor("wellbeingInsights", "Keyboard") + ": " + text
                        iconName: "expand_more"
                        variant: "tonal"
                        buttonHeight: Theme.buttonHeightXS
                        onClicked: selector.openDropdownMenu()
                    },
                    DButtonGroup {
                        id: metricToggle
                        size: "small"
                        buttonPadding: Theme.spacingS
                        checkEnabled: false
                        currentIndex: root.metricValues.indexOf(root.keyboardMetric)
                        model: root.metricLabels
                        onSelectionChanged: (index, selected) => {
                            if (selected && root.metricValues[index] !== root.keyboardMetric)
                                metricSelector.valueChanged(root.metricValues[index]);
                        }
                    }
                ]
            }
            KeyboardSummary {
                id: summary
                objectName: "digitalActivityKeyboardSummary"
                width: parent.width
                visible: !period.editorOpen
                report: root.report
                period: root.selection.kind
                keyboardMetric: root.keyboardMetric
                metricLabel: root.metricLabels[root.metricValues.indexOf(root.keyboardMetric)]
                measured: root.measured
            }
            KeyboardTrend { width: parent.width; visible: !period.editorOpen; points: root.report?.timeline ?? []; hourly: root.selection.kind === "day" }
            KeyboardHeatmap { width: parent.width; visible: !period.editorOpen; counts: root.report?.current?.counts ?? {}; observed: root.measured; repeats: root.keyboardMetric === "repeats" }

        }
    }
}
