// Shows scoped keyboard reports and collector status. Historical queries are issued only while visible.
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
    property bool managing: false
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property string keyboardMetric: "presses"
    property string deviceId: ""
    property string token: ""
    property var report: null
    property var catalog: []
    property string today: controller?.currentDate || Dates.dateKey(new Date())
    readonly property string status: controller?.keyboardState ?? "unavailable"
    readonly property bool measured: (report?.current?.observed_days ?? 0) > 0
    readonly property var connected: controller?.keyboardConnected ?? []
    readonly property var devices: catalog.map(item => {
        const available = item.members ? item.members.some(id => connected.includes(id)) : connected.includes(item.id);
        return Object.assign({}, item, {label: available ? item.name : I18n.trFor("wellbeingInsights", "%1 (disconnected)").arg(item.name)});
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
        controller.requestOperation(Object.assign({}, selection, {operation: "keyboard_query", device: deviceId, keyboard_metric: keyboardMetric, request_token: token}), "keyboardReport");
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
        if (managing) return management.handleEscape();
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
        function onArchiveChanged() { if (!root.controller?.results.keyboardReport) root.refresh(); }
        function onActionCompleted(operation, result, key) {
            if (key !== management.pending) return;
            management.pending = "";
            management.reset();
            root.deviceId = result.selection;
            root.refresh();
        }
        function onActionFailed(operation, message, key) {
            if (key !== management.pending) return;
            management.pending = "";
            management.error = message;
        }
    }

    DFlickable {
        id: reportScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.implicitHeight
        visible: !root.managing
        clip: true

        Column {
            id: body
            width: parent.width
            spacing: Theme.spacingM
            StyledText {
                text: I18n.trFor("wellbeingInsights", "Keyboard")
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
            }
            Row {
                width: parent.width
                spacing: Theme.spacingS
                DDropdown {
                    id: selector
                    width: Math.max(0, parent.width - manage.width - parent.spacing)
                    options: [I18n.trFor("wellbeingInsights", "All keyboards"), ...root.devices.map(item => item.label)]
                    optionValues: ["", ...root.devices.map(item => item.id)]
                    currentValue: root.deviceId
                    onValueChanged: value => {
                        if (value === root.deviceId) return;
                        root.deviceId = value;
                        root.refresh();
                    }
                }
                DActionButton {
                    id: manage
                    iconName: "edit"
                    enabled: root.catalog.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    tooltipText: I18n.trFor("wellbeingInsights", "Manage keyboards")
                    onClicked: root.managing = true
                }
            }
            Row {
                width: parent.width
                spacing: Theme.spacingS
                visible: root.status !== "tracking"
                readonly property bool actionable: ["disabled", "permission_denied", "setup_required", "incompatible", "unavailable", "session_unavailable"].includes(root.status)
                StyledText {
                    width: Math.max(0, parent.width - (retry.visible ? retry.width + parent.spacing : 0))
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.trFor("wellbeingInsights", root.collectorMessages[root.status] ?? "Keyboard collector unavailable")
                    color: Theme.surfaceText
                    wrapMode: Text.WordWrap
                }
                DButton {
                    id: retry
                    visible: parent.actionable
                    variant: "text"
                    text: root.status === "disabled" ? I18n.trFor("wellbeingInsights", "Enable") : I18n.trFor("wellbeingInsights", "Retry")
                    onClicked: root.statusAction()
                }
            }
            DDropdown {
                objectName: "keyboardMetricSelector"
                width: parent.width
                options: [I18n.trFor("wellbeingInsights", "Key presses"), I18n.trFor("wellbeingInsights", "Key repeats")]
                optionValues: ["presses", "repeats"]
                currentValue: root.keyboardMetric
                onValueChanged: value => {
                    if (value === root.keyboardMetric) return;
                    root.keyboardMetric = value;
                    root.report = null;
                    root.refresh();
                }
            }
            PeriodNavigation {
                id: period
                width: parent.width
                live: root.live && !root.managing
                selection: root.selection
                report: root.report
                today: root.today
                firstDay: root.controller?.firstDayOfWeek ?? 1
                onSelectionRequested: next => { root.selection = next; root.refresh(); }
            }
            Row {
                visible: !period.editorOpen
                width: parent.width
                spacing: Theme.spacingS
                MetricTile {
                    width: Math.max(1, (parent.width - parent.spacing) / 2)
                    label: root.keyboardMetric === "repeats" ? I18n.trFor("wellbeingInsights", "Key repeats") : I18n.trFor("wellbeingInsights", "Key presses")
                    iconName: "keyboard"
                    value: root.number(root.report?.current?.total)
                    showDelta: false
                    detail: {
                        if (!root.measured) return I18n.trFor("wellbeingInsights", "No tracking data");
                        const delta = root.report?.delta;
                        if (!delta) return "";
                        const sign = delta.value > 0 ? "+" : "";
                        const change = sign + root.number(delta.value);
                        const percent = delta.percent === null ? "" : " (" + sign + root.number(delta.percent, 1) + "%)";
                        return I18n.trFor("wellbeingInsights", "%1 vs previous period").arg(change + percent);
                    }
                }
                MetricTile {
                    width: Math.max(1, (parent.width - parent.spacing) / 2)
                    label: I18n.trFor("wellbeingInsights", "Average per observed day")
                    iconName: "today"
                    value: root.number(root.report?.current?.average, 1)
                    showDelta: false
                }
            }
            KeyboardTrend { width: parent.width; visible: !period.editorOpen; points: root.report?.timeline ?? [] }
            KeyboardHeatmap { width: parent.width; visible: !period.editorOpen; counts: root.report?.current?.counts ?? {}; observed: root.measured }
        }
    }
    DFlickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: management.implicitHeight
        visible: root.managing
        clip: true

        KeyboardManagement {
            id: management
            width: parent.width
            devices: root.catalog
            connected: root.connected
            onBack: root.managing = false
            onSubmitted: request => {
                error = "";
                pending = root.controller.runAction(request.operation, "", true, request);
            }
        }
    }
}
