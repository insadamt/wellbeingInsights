// Today's apps on the dashboard, most used first unless its options say otherwise. A row opens that app.
// Uses live rows when they are at hand and indexed archive pages otherwise.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash.Overview
import "Presentation.js" as Format
import "TodayCache.js" as TodayCache

Card {
    id: root
    objectName: "wellbeingTopAppsWidget"
    property var controller: null
    property bool live: false
    property var widgetOptions: ({})
    readonly property string metric: ["screen_time", "openings", "switches"].includes(widgetOptions.metric) ? widgetOptions.metric : "screen_time"
    readonly property string token: metric + ":" + (controller?.currentDate ?? "")
    readonly property var report: metric === "screen_time" ? controller?.todaySnapshot ?? null
        : controller?.results?.dashboardTopApps?.request_token === token ? TodayCache.snapshot(controller.results.dashboardTopApps, controller.currentDate) : null
    readonly property real most: Math.max(1, ...(report?.apps ?? []).map(app => app.seconds ?? 0))
    Accessible.name: I18n.trFor("wellbeingInsights", "Top apps")
    onLiveChanged: refresh()
    onTokenChanged: refresh()
    onControllerChanged: refresh()
    function refresh() {
        if (!live || !controller || !controller.currentDate) return;
        if (metric === "screen_time") { controller.refreshToday(); return; }
        controller.requestQuery({kind: "day", anchor: controller.currentDate, metric: metric, request_token: token}, "dashboardTopApps");
    }
    Connections {
        target: root.controller
        enabled: root.live && root.metric !== "screen_time"
        ignoreUnknownSignals: true
        function onActivityChanged() { root.refresh(); }
        function onArchiveChanged() { root.refresh(); }
    }
    AppPageCache {
        id: cache
        controller: root.controller
        report: root.report
        live: root.live
        selection: ({kind: "day", anchor: root.controller?.currentDate})
        currentOnly: true
        sort: root.widgetOptions.sort ?? "most"
        resultPrefix: "dashboardWidgetPage"
    }

    TileHead { id: head; title: I18n.trFor("wellbeingInsights", "Top apps"); ink: root.contentColor; reading: root.report ? Format.reportValue(root.report, "total") : "" }
    DListView {
        id: list
        objectName: "wellbeingTodayApps"
        anchors.top: head.bottom
        anchors.topMargin: Theme.spacingXS
        anchors.bottom: parent.bottom
        // The hover shape reaches past the figures, which end where the title line ends.
        x: -Theme.spacingS
        width: parent.width + Theme.spacingS * 2
        clip: true
        model: cache.total
        reuseItems: true
        fadeInitialRows: false
        delegate: DashboardAppRow {
            id: appRow
            required property int index
            property bool pooled: false
            width: list.width
            app: cache.row(index) ?? ({id: "", name: "", seconds: null, share: 0})
            metric: root.metric
            most: root.most
            enabled: !!cache.row(index)
            Component.onCompleted: cache.requestRow(index)
            onIndexChanged: if (!pooled) cache.requestRow(index)
            ListView.onPooled: pooled = true
            ListView.onReused: { pooled = false; cache.requestRow(index); }
            Connections { target: cache; function onPagesChanged() { Qt.callLater(() => { if (root.live && !appRow.pooled && appRow.visible) cache.requestRow(appRow.index); }); } }
            onInspectRequested: appId => root.controller?.openWindow(appId)
        }
    }
    Caption { visible: root.report !== null && cache.total === 0; anchors.centerIn: parent; text: I18n.trFor("wellbeingInsights", "No app was used yet today") }
}
