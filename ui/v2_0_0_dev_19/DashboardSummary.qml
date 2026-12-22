// Today in DankDash, as tiles the user can arrange. Every tile opens the page behind it. New tiles are only offered, so a
// saved arrangement stays as it was. Depends on DMS's widget grid and the shared controller.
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
    // The tiles that read the five-track report; without one of them on screen it is never asked for.
    readonly property bool usesTracks: grid.widgets.some(widget => ["tracks", "keys", "clicks", "network", "aiTokens"].includes(widget.id))
    widgetGrid: grid
    implicitHeight: header.implicitHeight + Theme.spacingM + grid.implicitHeight
    focusTarget: openButton
    onLiveChanged: if (live) controller?.refreshDashboard()
    onControllerChanged: if (live) controller?.refreshDashboard()
    onMetricChanged: if (live) controller?.refreshDashboard()
    function handleKeyEvent(event) { return grid.handleKeyEvent(event); }
    function tr(text) { return I18n.trFor(pluginId, text); }
    Connections {
        target: root.controller
        enabled: root.live && root.metric !== "screen_time"
        function onActivityChanged() { root.controller.refreshDashboard(); }
        function onArchiveChanged() { root.controller.refreshDashboard(); }
        function onCurrentDateChanged() { Qt.callLater(() => { if (root.live) root.controller?.refreshDashboard(); }); }
    }
    OverviewReport { id: tracks; controller: root.controller; live: root.live && root.usesTracks; key: "dashboardOverview"; selection: ({kind: "day", anchor: root.controller?.currentDate ?? ""}) }
    Row {
        id: header
        width: parent.width
        spacing: Theme.spacingS
        DIcon { anchors.verticalCenter: parent.verticalCenter; name: "digital_wellbeing"; size: Theme.iconSizeLarge; color: Theme.primary }
        StyledText { horizontalAlignment: Text.AlignLeft; width: Math.max(0, parent.width - Theme.iconSizeLarge - openButton.width - parent.spacing * 2); anchors.verticalCenter: parent.verticalCenter; text: root.tr("Today"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
        DButton { id: openButton; objectName: "wellbeingOpenInsights"; text: root.tr("Open"); iconName: "open_in_new"; variant: "tonal"; buttonHeight: Theme.buttonHeightXS; maximumWidth: parent.width * 0.65; enabled: !!root.controller; onClicked: root.controller.openWindow() }
    }
    DashWidgetGrid {
        id: grid
        objectName: "wellbeingDashboardGrid"
        anchors.top: header.bottom
        anchors.topMargin: Theme.spacingM
        width: parent.width
        entryId: root.entryId
        live: root.live
        editMode: root.editMode
        definitions: [
            {id: "tracks", text: root.tr("Today by the hour"), icon: "view_timeline", component: tracksWidget, w: 4, h: 3, minW: 2, minH: 2, maxW: 4, maxH: 5},
            {id: "topApps", text: root.tr("Top apps"), icon: "apps", component: appsWidget, w: 2, h: 3, minW: 1, minH: 2, maxW: 4, maxH: 8,
             options: [DashRegistry.choice("metric", root.tr("Metric"), "screen_time", [{value: "screen_time", text: root.tr("Screen time")}, {value: "openings", text: root.tr("App openings")}, {value: "switches", text: root.tr("App switches")}]),
                       DashRegistry.choice("sort", root.tr("Sort"), "most", [{value: "most", text: root.tr("Most activity")}, {value: "least", text: root.tr("Least activity")}, {value: "name", text: root.tr("Name")}])]},
            {id: "weeklyActivity", text: root.tr("Last 7 days"), icon: "bar_chart", component: weeklyWidget, w: 2, h: 3, minW: 1, minH: 2, maxW: 4, maxH: 6},
            {id: "screenTime", text: root.tr("Screen time"), icon: "schedule", component: screenTimeWidget, w: 1, h: 1, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "todayTotal", text: root.tr("App openings"), icon: "open_in_new", component: totalWidget, w: 1, h: 1, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "appSwitches", text: root.tr("App switches"), icon: "swap_horiz", component: switchesWidget, w: 1, h: 1, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "keys", text: root.tr("Key presses"), icon: "keyboard", component: keysWidget, w: 1, h: 1, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "clicks", text: root.tr("Clicks"), icon: "mouse", component: clicksWidget, w: 1, h: 1, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "network", text: root.tr("Data"), icon: "swap_vert", component: networkWidget, w: 1, h: 1, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "aiTokens", text: root.tr("AI tokens"), icon: "token", component: aiWidget, w: 1, h: 1, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false},
            {id: "comparison", text: root.tr("Today and yesterday"), icon: "compare_arrows", component: comparisonWidget, w: 2, h: 1, minW: 1, minH: 1, maxW: 4, maxH: 4, enabled: false}
        ]
    }
    Component { id: totalWidget; DashboardMetricWidget { controller: root.controller; metric: "openings" } }
    Component { id: appsWidget; DashboardAppsWidget { controller: root.controller } }
    Component { id: weeklyWidget; DashboardWeeklyWidget { controller: root.controller; metric: root.metric; todayReport: root.report } }
    Component { id: screenTimeWidget; DashboardMetricWidget { controller: root.controller; metric: "screen_time" } }
    Component { id: switchesWidget; DashboardMetricWidget { controller: root.controller; metric: "switches" } }
    Component { id: tracksWidget; DashboardTracksWidget { controller: root.controller; report: tracks.report } }
    Component { id: keysWidget; DashboardTrackWidget { controller: root.controller; report: tracks.report; source: "keyboard" } }
    Component { id: clicksWidget; DashboardTrackWidget { controller: root.controller; report: tracks.report; source: "pointing" } }
    Component { id: networkWidget; DashboardTrackWidget { controller: root.controller; report: tracks.report; source: "network" } }
    Component { id: aiWidget; DashboardTrackWidget { controller: root.controller; report: tracks.report; source: "ai" } }
    Component { id: comparisonWidget; DashboardComparisonWidget { controller: root.controller; report: root.report; metric: root.metric } }
}
