// Independent Today metric widget; depends on shared live screen time and bounded activity queries.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash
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
    readonly property bool wide: width >= DashMetrics.gridRowUnit * 2
    readonly property bool tall: height >= DashMetrics.gridRowUnit * 2
    readonly property real valueSize: wide && tall ? Theme.fontSizeDisplay : !wide && !tall ? DashMetrics.tileValueSizeCompact : Theme.fontSizeXXLarge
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
        anchors.bottom: parent.bottom
        spacing: Theme.spacingXS
        StyledText { objectName: "wellbeingMetricValue"; width: parent.width; text: Format.reportValue(root.report, "total"); color: root.contentColor; font.pixelSize: root.valueSize; minimumPixelSize: Theme.fontSizeLarge; fontSizeMode: Text.HorizontalFit; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        DeltaBadge { visible: root.showComparison && root.tall && parent.parent.height >= implicitHeight + root.valueSize + Theme.spacingXS * 2; metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison; period: root.report?.period ?? "day" }
    }
}
