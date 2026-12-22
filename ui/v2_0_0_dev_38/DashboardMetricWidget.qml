// Screen time, app openings or app switches of today as a dashboard tile with the last seven days.
import QtQuick
import qs.Common
import "Presentation.js" as Format
import "TodayCache.js" as TodayCache

DashboardTile {
    id: root
    objectName: "wellbeingMetricWidget_" + metric
    property string metric: "screen_time"
    property bool live: false
    readonly property string resultKey: "dashboardMetric_" + metric
    readonly property string token: metric + ":" + (controller?.currentDate ?? "")
    readonly property var report: metric === "screen_time" ? controller?.todaySnapshot ?? null
        : controller?.results?.[resultKey]?.request_token === token ? TodayCache.snapshot(controller.results[resultKey], controller.currentDate) : null
    page: "insights"
    label: I18n.trFor("wellbeingInsights", Format.metricLabel(metric))
    value: Format.reportValue(report, "total")
    number: report?.current?.total ?? 0
    delta: report?.total_delta ?? null
    exact: Format.deltaTime(delta, metric)
    basis: report?.comparison_basis ?? null
    previous: report?.comparison?.available ? Format.measurement(report.previous?.total, metric) : ""
    bars: {
        const recent = (report?.trend ?? []).map(entry => entry.observed === false ? null : typeof entry.value === "object" ? entry.value?.total ?? null : entry.value);
        return recent.length ? recent.slice(0, -1).concat([report.current.total]) : [];
    }
    current: bars.length - 1
    onLiveChanged: refresh()
    onTokenChanged: refresh()
    onControllerChanged: refresh()
    // A tile opened from here shows the same measure on its page.
    onClicked: controller.selectMetric(metric)
    function refresh() {
        if (!live || !controller || metric === "screen_time" || !controller.currentDate) return;
        controller.requestQuery({kind: "day", anchor: controller.currentDate, metric: metric, request_token: token}, resultKey);
    }
    Connections {
        target: root.controller
        enabled: root.live && root.metric !== "screen_time"
        ignoreUnknownSignals: true
        function onActivityChanged() { root.refresh(); }
        function onArchiveChanged() { root.refresh(); }
    }
}
