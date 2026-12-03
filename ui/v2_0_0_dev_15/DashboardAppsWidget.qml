// Sortable Today app widget; uses live rows when available and indexed archive pages otherwise.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash.Overview
import "TodayCache.js" as TodayCache

Card {
    id: root
    objectName: "wellbeingTopAppsWidget"
    property var controller: null
    property bool live: false
    property var widgetOptions: ({})
    readonly property string metric: ["screen_time", "openings", "switches"].includes(widgetOptions.metric) ? widgetOptions.metric : "screen_time"
    readonly property string sort: widgetOptions.sort ?? "most"
    readonly property string token: metric + ":" + (controller?.currentDate ?? "")
    readonly property var report: metric === "screen_time" ? controller?.todaySnapshot ?? null
        : controller?.results.dashboardTopApps?.request_token === token
          ? TodayCache.snapshot(controller.results.dashboardTopApps, controller.currentDate) : null
    title: I18n.trFor("wellbeingInsights", "Top apps")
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
        sort: root.sort
        resultPrefix: "dashboardWidgetPage"
    }
    DListView {
        id: list
        objectName: "wellbeingTodayApps"
        width: parent.width
        height: parent.height
        clip: true
        spacing: Theme.spacingXS
        model: cache.total
        reuseItems: true
        fadeInitialRows: false
        delegate: DashboardCompactAppRow {
            id: appRow
            required property int index
            property bool pooled: false
            width: list.width
            app: cache.row(index) ?? ({id: "", name: I18n.trFor("wellbeingInsights", "Loading…"), seconds: 0, share: 0})
            metric: root.metric
            enabled: !!cache.row(index)
            firstInGroup: index === 0
            lastInGroup: index === list.count - 1
            Component.onCompleted: cache.requestRow(index)
            onIndexChanged: if (!pooled) cache.requestRow(index)
            ListView.onPooled: pooled = true
            ListView.onReused: { pooled = false; cache.requestRow(index); }
            Connections { target: cache; function onPagesChanged() { Qt.callLater(() => { if (root.live && !appRow.pooled && appRow.visible) cache.requestRow(appRow.index); }); } }
            onInspectRequested: appId => root.controller?.openWindow(appId)
        }
    }
    StyledText { visible: cache.total === 0; width: parent.width; text: root.report ? I18n.trFor("wellbeingInsights", "No activity recorded today") : I18n.trFor("wellbeingInsights", "Loading…"); color: root.mutedColor; wrapMode: Text.WordWrap }
}
