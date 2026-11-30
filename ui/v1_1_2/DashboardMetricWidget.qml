// Independent Today metric widget; depends on shared live screen time and bounded activity queries.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format
import "TodayCache.js" as TodayCache

DashboardWidgetCard {
    id: root
    objectName: "wellbeingMetricWidget_" + metric
    property var controller: null
    property string metric: "screen_time"
    property bool live: false
    readonly property string token: metric + ":" + (controller?.currentDate ?? "")
    readonly property var report: metric === "screen_time" ? controller?.todaySnapshot ?? null
        : controller?.results.dashboardSwitchMetric?.request_token === token
          ? TodayCache.snapshot(controller.results.dashboardSwitchMetric, controller.currentDate) : null
    title: I18n.trFor("wellbeingInsights", Format.metricLabel(metric))
    clickable: !!controller
    onClicked: controller?.openWindow()
    onLiveChanged: refresh()
    onTokenChanged: refresh()
    onControllerChanged: refresh()
    function refresh() {
        if (!live || !controller || metric === "screen_time" || !controller.currentDate) return;
        controller.requestQuery({kind: "day", anchor: controller.currentDate, metric: metric, request_token: token}, "dashboardSwitchMetric");
    }
    Connections {
        target: root.controller
        enabled: root.live && root.metric !== "screen_time"
        function onActivityChanged() { root.refresh(); }
        function onArchiveChanged() { root.refresh(); }
    }
    Column {
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingXS
        StyledText { objectName: "wellbeingMetricValue"; width: parent.width; text: Format.reportValue(root.report, "total"); color: root.contentColor; font.pixelSize: Math.min(Theme.fontSizeXXLarge, Math.max(Theme.fontSizeLarge, parent.parent.height * 0.7)); font.weight: Theme.fontWeightMedium; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        DeltaBadge { visible: parent.parent.height >= implicitHeight + Theme.fontSizeXXLarge + Theme.spacingXS; metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison }
    }
}
