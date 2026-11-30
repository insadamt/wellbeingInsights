// Seven-day activity widget; depends on bounded archive queries and the live Today snapshot.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

DashboardWidgetCard {
    id: root
    objectName: "wellbeingWeeklyWidget"
    property var controller: null
    property var todayReport: null
    property string metric: "screen_time"
    property bool live: false
    readonly property string token: metric + ":" + (controller?.currentDate ?? "")
    readonly property var report: controller?.results.dashboardWidgetWeek?.request_token === token ? controller.results.dashboardWidgetWeek : null
    readonly property var buckets: {
        const source = report?.chart ?? [];
        return source.map(bucket => bucket.date === controller?.currentDate && todayReport ? Object.assign({}, bucket, {seconds: todayReport.current.total, observed_days: todayReport.current.observed_days}) : bucket);
    }
    readonly property real maximum: Math.max(1, ...buckets.map(bucket => bucket.seconds))
    title: I18n.trFor("wellbeingInsights", "Weekly activity")
    Accessible.name: title
    Accessible.description: buckets.map(bucket => bucket.date + ": " + (bucket.observed_days ? Format.measurement(bucket.seconds, metric) : I18n.trFor("wellbeingInsights", "No tracking data"))).join(", ")
    onLiveChanged: refresh()
    onTokenChanged: refresh()
    onControllerChanged: refresh()
    function refresh() {
        if (!live || !controller || !controller.currentDate) return;
        const end = Format.parseDate(controller.currentDate);
        if (!end) return;
        const start = new Date(end); start.setDate(start.getDate() - 6);
        controller.requestQuery({kind: "custom", start: Format.dateKey(start), end: controller.currentDate, metric: metric, request_token: token}, "dashboardWidgetWeek");
    }
    Connections { target: root.controller; enabled: root.live; function onArchiveChanged() { root.refresh(); } }
    Row {
        width: parent.width
        height: parent.height
        spacing: Theme.spacingXS
        Repeater {
            model: root.buckets
            Column {
                required property var modelData
                width: Math.max(0, (parent.width - parent.spacing * 6) / 7)
                height: parent.height
                spacing: Theme.spacingXS
                Item {
                    width: parent.width
                    height: Math.max(0, parent.height - day.implicitHeight - parent.spacing)
                    Rectangle { anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; width: bar.width; height: parent.height; radius: width / 2; color: Theme.withAlpha(root.contentColor, 0.07) }
                    Rectangle { id: bar; anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; width: Math.max(2, Math.min(18, parent.width * 0.4)); height: modelData.observed_days ? Math.max(2, parent.height * modelData.seconds / root.maximum) : 0; radius: Math.min(width, height) / 2; color: Theme.withAlpha(root.accentColor, modelData.date === root.controller?.currentDate ? 1 : 0.62) }
                }
                StyledText { id: day; width: parent.width; text: Qt.formatDate(Format.parseDate(modelData.date), parent.width < Theme.fontSizeSmall * 3 ? "d" : "ddd"); horizontalAlignment: Text.AlignHCenter; color: root.mutedColor; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight }
            }
        }
    }
    StyledText { visible: !root.report; text: I18n.trFor("wellbeingInsights", "Loading…"); color: root.mutedColor }
}
