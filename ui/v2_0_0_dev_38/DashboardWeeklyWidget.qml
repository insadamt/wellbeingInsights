// The last seven days of the chosen measure. The pointer reads one day; at rest the average of the recorded days shows.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash.Overview
import "Ink.js" as Ink
import "Presentation.js" as Format

Card {
    id: root
    objectName: "wellbeingWeeklyWidget"
    property var controller: null
    property var todayReport: null
    property string metric: "screen_time"
    property bool live: false
    readonly property string token: metric + ":" + (controller?.currentDate ?? "")
    readonly property var report: controller?.results?.dashboardWidgetWeek?.request_token === token ? controller.results.dashboardWidgetWeek : null
    readonly property var days: (report?.chart ?? []).map(day => day.date === controller?.currentDate && todayReport ? Object.assign({}, day, {seconds: todayReport.current.total, observed_days: todayReport.current.observed_days}) : day)
    // Today is still running, so the average is of the days before it.
    readonly property var complete: days.filter(day => day.observed_days && day.date !== controller?.currentDate)
    readonly property int marked: pointer.containsMouse ? bars.indexAt(pointer.mouseX) : -1
    readonly property var markedDay: days[marked] ?? null
    clickable: !!controller
    readonly property string label: I18n.trFor("wellbeingInsights", "%1, last 7 days").arg(I18n.trFor("wellbeingInsights", Format.metricLabel(metric)))
    Accessible.name: label
    Accessible.description: days.map(day => day.date + ": " + reading(day)).join(", ")
    onClicked: controller.openWindow("", "insights")
    onLiveChanged: refresh()
    onTokenChanged: refresh()
    onControllerChanged: refresh()
    function reading(day) { return day.observed_days ? Format.measurement(day.seconds, metric) : I18n.trFor("wellbeingInsights", "Not recorded"); }
    function refresh() {
        const end = live && controller?.currentDate ? Format.parseDate(controller.currentDate) : null;
        if (!end) return;
        const start = new Date(end);
        start.setDate(start.getDate() - 6);
        controller.requestQuery({kind: "custom", start: Format.dateKey(start), end: controller.currentDate, metric: metric, request_token: token}, "dashboardWidgetWeek");
    }
    Connections { target: root.controller; enabled: root.live; ignoreUnknownSignals: true; function onArchiveChanged() { root.refresh(); } }

    TileHead {
        id: head
        title: root.label
        ink: root.contentColor
        lit: root.markedDay !== null
        reading: root.markedDay ? Format.parseDate(root.markedDay.date).toLocaleDateString(Qt.locale(), "ddd d") + "  " + root.reading(root.markedDay)
            : root.complete.length ? I18n.trFor("wellbeingInsights", "%1 a day").arg(Format.measurement(Math.round(root.complete.reduce((sum, day) => sum + day.seconds, 0) / root.complete.length), root.metric)) : ""
    }
    Bars {
        id: bars
        anchors.top: head.bottom
        anchors.topMargin: Theme.spacingS
        width: parent.width
        height: Math.max(0, parent.height - y - labels.height - Theme.spacingXS)
        values: root.days.map(day => day.observed_days ? day.seconds : null)
        highlighted: root.marked
        selected: root.days.length - 1
        ink: root.contentColor
        ground: root.color
        widestBar: 34
    }
    Rectangle { y: bars.y + bars.height; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(root.contentColor, Ink.strongLine) }
    Item {
        id: labels
        anchors.bottom: parent.bottom
        width: parent.width
        height: Theme.fontSizeSmall + Theme.spacingXS
        Repeater {
            model: root.days.length
            Caption {
                required property int index
                x: bars.centerOf(index) - width / 2
                y: labels.height - height
                text: Format.parseDate(root.days[index]?.date ?? "")?.toLocaleDateString(Qt.locale(), bars.slot < Theme.fontSizeMedium * 2.4 ? "d" : "ddd") ?? ""
                color: Theme.withAlpha(root.contentColor, index === root.marked || index === root.days.length - 1 ? 1 : Ink.secondary)
            }
        }
    }
    MouseArea { id: pointer; anchors.fill: bars; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
