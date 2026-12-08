// Seven-day activity widget with Today emphasis and per-bar hover tooltips.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash.Overview
import "Presentation.js" as Format

Card {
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
        visible: !!root.report
        width: parent.width
        height: parent.height
        spacing: Theme.spacingXS
        Repeater {
            model: root.buckets
            Column {
                id: barColumn
                required property var modelData
                readonly property bool isToday: modelData.date === root.controller?.currentDate
                readonly property string tipText: Qt.formatDate(Format.parseDate(modelData.date), "ddd, d MMM") + " · "
                    + (modelData.observed_days ? Format.measurement(modelData.seconds, root.metric) : I18n.trFor("wellbeingInsights", "No tracking data"))
                width: Math.max(0, (parent.width - parent.spacing * 6) / 7)
                height: parent.height
                spacing: Theme.spacingXS
                Item {
                    width: parent.width
                    height: Math.max(0, parent.height - day.implicitHeight - parent.spacing)
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.max(4, Math.min(36, parent.width * 0.55))
                        height: barColumn.modelData.observed_days ? Math.max(3, parent.height * barColumn.modelData.seconds / root.maximum) : 0
                        radius: Math.min(width / 2, 6)
                        color: barHover.hovered || barColumn.isToday ? root.accentColor : Theme.withAlpha(root.accentColor, 0.45)
                    }
                    DTooltipV2 { id: barTip }
                    HoverHandler {
                        id: barHover
                        onHoveredChanged: if (hovered) barTip.show(barColumn.tipText, barColumn, 0, 0, "top"); else barTip.hide()
                    }
                }
                StyledText {
                    id: day
                    width: parent.width
                    text: Qt.formatDate(Format.parseDate(barColumn.modelData.date), parent.width < Theme.fontSizeMedium * 2.5 ? "d" : "ddd")
                    horizontalAlignment: Text.AlignHCenter
                    color: barColumn.isToday ? root.contentColor : root.mutedColor
                    font.weight: barColumn.isToday ? Theme.fontWeightMedium : Font.Normal
                    font.pixelSize: parent.width < Theme.fontSizeMedium * 2 ? Theme.fontSizeSmall : Theme.fontSizeMedium
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
            }
        }
    }
    StyledText { visible: !root.report; text: I18n.trFor("wellbeingInsights", "Loading…"); color: root.mutedColor }
}
