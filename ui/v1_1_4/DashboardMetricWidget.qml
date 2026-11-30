// Independent Today metric widget; depends on shared live screen time and bounded activity queries.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash.Overview
import "Presentation.js" as Format
import "TodayCache.js" as TodayCache

Card {
    id: root
    objectName: "wellbeingMetricWidget_" + metric
    property var controller: null
    property string metric: "screen_time"
    property bool live: false
    property bool showComparison: true
    readonly property string resultKey: "dashboardMetric_" + metric
    readonly property string token: metric + ":" + (controller?.currentDate ?? "")
    readonly property var report: metric === "screen_time" ? controller?.todaySnapshot ?? null
        : controller?.results[resultKey]?.request_token === token
          ? TodayCache.snapshot(controller.results[resultKey], controller.currentDate) : null
    title: I18n.trFor("wellbeingInsights", Format.metricLabel(metric))
    clickable: !!controller
    onClicked: controller?.openWindow()
    onLiveChanged: refresh()
    onTokenChanged: refresh()
    onControllerChanged: refresh()
    function refresh() {
        if (!live || !controller || metric === "screen_time" || !controller.currentDate) return;
        controller.requestQuery({kind: "day", anchor: controller.currentDate, metric: metric, request_token: token}, resultKey);
    }
    Connections {
        target: root.controller
        enabled: root.live && root.metric !== "screen_time"
        function onActivityChanged() { root.refresh(); }
        function onArchiveChanged() { root.refresh(); }
    }
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        StyledText { objectName: "wellbeingMetricValue"; width: parent.width; text: Format.reportValue(root.report, "total"); color: root.contentColor; font.pixelSize: parent.parent.height < 60 ? Theme.fontSizeLarge : Theme.fontSizeXXLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
        DeltaBadge { visible: root.showComparison && parent.parent.height >= implicitHeight + Theme.fontSizeXXLarge + Theme.spacingXS; metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison }
    }
}
