// Scoped keyboard reports with streamlined toolbar and above-the-fold analytics.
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

            Grid {
                id: controlsBar
                objectName: "digitalActivityKeyboardToolbar"
                width: parent.width
                columns: width >= Theme.fontSizeMedium * 30 ? 2 : 1
                spacing: Theme.spacingS
                StyledText {
                    width: controlsBar.columns === 2 ? controlsBar.width - selectorTrigger.width - controlsBar.spacing : controlsBar.width
                    height: selectorTrigger.height
                    verticalAlignment: Text.AlignVCenter
                    text: I18n.trFor("wellbeingInsights", "Keyboard activity")
                    font.pixelSize: Theme.fontSizeLarge + 3
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
                DButton {
                    id: selectorTrigger
                    objectName: "digitalActivityKeyboardDeviceSelector"
                    width: controlsBar.columns === 2 ? Math.min(340, controlsBar.width * 0.5) : controlsBar.width
                    maximumWidth: width
                    tooltipText: deviceLabelMetrics.advanceWidth > maximumLabelWidth ? text : null
                    TextMetrics {
                        id: deviceLabelMetrics
                        text: selectorTrigger.text
                        font.pixelSize: selectorTrigger.labelSize
                        font.weight: Theme.fontWeightMedium
                        font.family: Theme.fontFamily
                    }
                    text: root.devices.find(item => item.id === root.deviceId)?.label
                        ?? I18n.trFor("wellbeingInsights", "All keyboards")
                    Accessible.name: I18n.trFor("wellbeingInsights", "Keyboard") + ": " + text
                    iconName: "expand_more"
                    variant: "tonal"
                    buttonHeight: Theme.buttonHeightXS
                    onClicked: selector.openDropdownMenu()
                }
            }
            DDropdown {
                id: selector
                showTrigger: false
                popupAnchorItem: selectorTrigger
                focusReturnTarget: selectorTrigger
                dropdownWidth: Math.ceil(selectorTrigger.width)
                showLabel: false
                alignPopupRight: true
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
                            color: statusCard.isError ? Theme.error : Theme.surfaceVariantText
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
            }
            DCard {
                id: summary
                objectName: "digitalActivityKeyboardSummary"
                width: parent.width
                visible: !period.editorOpen
                readonly property bool daily: root.selection.kind === "day"
                readonly property string metricLabel: root.metricLabels[root.metricValues.indexOf(root.keyboardMetric)]
                readonly property int valueSize: Math.round(Math.max(Theme.fontSizeLarge + 6, Math.min(48, width * 0.075)))
                readonly property var delta: root.report?.delta ?? null
                implicitHeight: metrics.implicitHeight + pad * 2
                color: Theme.surfaceContainerHigh
                border.width: Theme.outlineWidth
                border.color: Theme.withAlpha(Theme.outline, 0.28)

                Column {
                    id: metrics
                    width: parent.width
                    spacing: Theme.spacingS
                    Grid {
                        id: summaryHeader
                        width: parent.width
                        columns: width >= Theme.fontSizeMedium * 33 ? 2 : 1
                        spacing: Theme.spacingS
                        Row {
                            width: summaryHeader.columns === 2 ? summaryHeader.width - metricToggle.width - summaryHeader.spacing : summaryHeader.width
                            height: metricToggle.height
                            spacing: Theme.spacingXS
                            DIcon {
                                visible: summary.daily
                                name: "keyboard"
                                size: Theme.iconSizeSmall
                                color: summary.mutedColor
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - (summary.daily ? Theme.iconSizeSmall + parent.spacing : 0)
                                text: summary.daily ? summary.metricLabel : I18n.trFor("wellbeingInsights", "Keyboard statistics")
                                elide: Text.ElideRight
                                color: summary.mutedColor
                            }
                        }
                        DButtonGroup {
                            id: metricToggle
                            width: summaryHeader.columns === 2 ? Math.min(240, summaryHeader.width * 0.56) : summaryHeader.width
                            fillWidth: true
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
                    }
                    Grid {
                        id: figures
                        width: parent.width
                        columns: !summary.daily && width >= Theme.fontSizeMedium * 25 ? 2 : 1
                        spacing: Theme.spacingM
                        readonly property real figureWidth: (width - spacing * (columns - 1)) / columns
                        Column {
                            width: figures.figureWidth
                            spacing: Theme.spacingXS
                            Row {
                                width: parent.width
                                visible: !summary.daily
                                spacing: Theme.spacingXS
                                DIcon { name: "keyboard"; size: Theme.iconSizeSmall; color: summary.mutedColor }
                                StyledText {
                                    width: parent.width - Theme.iconSizeSmall - parent.spacing
                                    text: root.keyboardMetric === "presses" ? I18n.trFor("wellbeingInsights", "Total key presses")
                                        : I18n.trFor("wellbeingInsights", "Total key repeats")
                                    color: summary.mutedColor
                                    elide: Text.ElideRight
                                }
                            }
                            StyledText {
                                width: parent.width
                                text: root.number(root.report?.current?.total)
                                font.pixelSize: summary.valueSize
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: Theme.fontSizeMedium
                                color: summary.contentColor
                            }
                            DeltaBadge {
                                visible: root.measured
                                delta: summary.delta ? {seconds: summary.delta.value, percent: summary.delta.percent} : null
                                metric: "openings"
                            }
                        }
                        Column {
                            objectName: "digitalActivityKeyboardAverage"
                            visible: !summary.daily
                            width: figures.figureWidth
                            spacing: Theme.spacingXS
                            Row {
                                width: parent.width
                                spacing: Theme.spacingXS
                                DIcon { name: "bar_chart"; size: Theme.iconSizeSmall; color: summary.mutedColor }
                                StyledText {
                                    width: parent.width - Theme.iconSizeSmall - parent.spacing
                                    text: I18n.trFor("wellbeingInsights", "Daily average")
                                    color: summary.mutedColor
                                    elide: Text.ElideRight
                                }
                            }
                            StyledText {
                                width: parent.width
                                text: root.number(root.report?.current?.average)
                                font.pixelSize: summary.valueSize
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: Theme.fontSizeMedium
                                color: summary.contentColor
                            }
                            StyledText {
                                visible: root.measured
                                width: parent.width
                                text: root.report?.current?.observed_days === 1
                                    ? I18n.trFor("wellbeingInsights", "1 observed day")
                                    : I18n.trFor("wellbeingInsights", "%1 observed days").arg(root.number(root.report?.current?.observed_days))
                                color: summary.mutedColor
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
            KeyboardTrend { width: parent.width; visible: !period.editorOpen; points: root.report?.timeline ?? []; hourly: summary.daily }
            KeyboardHeatmap { width: parent.width; visible: !period.editorOpen; counts: root.report?.current?.counts ?? {}; observed: root.measured; repeats: root.keyboardMetric === "repeats" }

        }
    }
}
