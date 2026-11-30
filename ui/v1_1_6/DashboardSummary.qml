// Editable Today dashboard; depends on DMS widget grid and the shared activity controller.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Modules.DDash
import "Presentation.js" as Format

DashTabComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property string metric: controller?.metric ?? "screen_time"
    readonly property var report: controller?.dashboardSnapshot ?? null
    widgetGrid: grid
    implicitHeight: header.implicitHeight + Theme.spacingM + grid.implicitHeight
    focusTarget: openButton
    onLiveChanged: if (live) controller?.refreshDashboard()
    onControllerChanged: if (live) controller?.refreshDashboard()
    onMetricChanged: if (live) controller?.refreshDashboard()
    function handleKeyEvent(event) { return grid.handleKeyEvent(event); }
    Connections {
        target: root.controller
        enabled: root.live && root.metric !== "screen_time"
        function onActivityChanged() { root.controller.refreshDashboard(); }
        function onArchiveChanged() { root.controller.refreshDashboard(); }
        function onCurrentDateChanged() { Qt.callLater(() => { if (root.live) root.controller?.refreshDashboard(); }); }
    }
    Row {
        id: header
        width: parent.width
        spacing: Theme.spacingS
        DIcon { anchors.verticalCenter: parent.verticalCenter; name: "digital_wellbeing"; size: Theme.iconSizeLarge; color: Theme.surfaceText }
        StyledText { width: Math.max(0, parent.width - Theme.iconSizeLarge - openButton.width - parent.spacing * 2); anchors.verticalCenter: parent.verticalCenter; text: I18n.trFor(root.pluginId, "Today"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
        DButton { id: openButton; objectName: "wellbeingOpenInsights"; text: I18n.trFor(root.pluginId, "Open insights"); iconName: "open_in_new"; variant: "tonal"; maximumWidth: parent.width * 0.65; enabled: !!root.controller; onClicked: root.controller.openWindow() }
    }
    DashWidgetGrid {
        id: grid
        objectName: "wellbeingDashboardGrid"
        anchors.top: header.bottom
        anchors.topMargin: Math.min(Theme.spacingXL * 2, Math.max(Theme.spacingM, (root.height - header.implicitHeight - implicitHeight) / 2))
        width: parent.width
        entryId: root.entryId
        live: root.live
        editMode: root.editMode
        definitions: [
            {id: "todayTotal", text: I18n.trFor(root.pluginId, "App openings"), icon: "open_in_new", component: totalWidget, w: 1, h: 2, minW: 1, minH: 1, maxW: 4, maxH: 4},
            {id: "topApps", text: I18n.trFor(root.pluginId, "Top apps"), icon: "apps", component: appsWidget, w: 2, h: 3, minW: 1, minH: 2, maxW: 4, maxH: 8,
             options: [DashRegistry.choice("metric", I18n.trFor(root.pluginId, "Metric"), "screen_time", [{value: "screen_time", text: I18n.trFor(root.pluginId, "Screen time")}, {value: "openings", text: I18n.trFor(root.pluginId, "App openings")}, {value: "switches", text: I18n.trFor(root.pluginId, "App switches")}]),
                       DashRegistry.choice("sort", I18n.trFor(root.pluginId, "Sort"), "most", [{value: "most", text: I18n.trFor(root.pluginId, "Most activity")}, {value: "least", text: I18n.trFor(root.pluginId, "Least activity")}, {value: "name", text: I18n.trFor(root.pluginId, "Name")}])]},
            {id: "weeklyActivity", text: I18n.trFor(root.pluginId, "Weekly activity"), icon: "bar_chart", component: weeklyWidget, w: 2, h: 2, minW: 1, minH: 2, maxW: 4, maxH: 6},
            {id: "screenTime", text: I18n.trFor(root.pluginId, "Screen time"), icon: "schedule", component: screenTimeWidget, w: 1, h: 2, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "appSwitches", text: I18n.trFor(root.pluginId, "App switches"), icon: "swap_horiz", component: switchesWidget, w: 1, h: 2, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "comparison", text: I18n.trFor(root.pluginId, "Activity comparison"), icon: "compare_arrows", component: comparisonWidget, w: 2, h: 2, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false}
        ]
    }
    Component { id: totalWidget; DashboardMetricWidget { controller: root.controller; metric: "openings"; showComparison: false } }
    Component { id: appsWidget; DashboardAppsWidget { controller: root.controller } }
    Component { id: weeklyWidget; DashboardWeeklyWidget { controller: root.controller; metric: root.metric; todayReport: root.report } }
    Component { id: screenTimeWidget; DashboardMetricWidget { controller: root.controller; metric: "screen_time" } }
    Component { id: switchesWidget; DashboardMetricWidget { controller: root.controller; metric: "switches" } }
    Component { id: comparisonWidget; DashboardComparisonWidget { controller: root.controller; report: root.report; metric: root.metric } }
}
