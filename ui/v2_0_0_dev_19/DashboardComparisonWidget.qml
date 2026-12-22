// Today beside yesterday on the same scale. While today runs, yesterday counts only up to the same hour when its hours
// are known; otherwise its full day is named as such.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash.Overview
import "Comparison.js" as Comparison
import "Ink.js" as Ink
import "Presentation.js" as Format

Card {
    id: root
    objectName: "wellbeingComparisonWidget"
    property var controller: null
    property var report: null
    property string metric: "screen_time"
    readonly property real now: report?.current?.total ?? 0
    readonly property bool known: report?.comparison?.available ?? false
    readonly property real before: known ? report.previous?.total ?? 0 : 0
    readonly property string mode: Comparison.mode(report?.comparison_basis, "day")
    clickable: !!controller
    clipContent: true
    Accessible.name: I18n.trFor("wellbeingInsights", "Today and yesterday")
    onClicked: controller.openWindow("", "insights")

    TileHead { id: head; title: I18n.trFor("wellbeingInsights", Format.metricLabel(root.metric)); ink: root.contentColor }
    Change { anchors.right: parent.right; anchors.verticalCenter: head.verticalCenter; visible: known && Comparison.hasPercent(root.report?.comparison_basis, "day"); delta: root.report?.total_delta ?? null; exact: Format.deltaTime(delta, root.metric); focusPolicy: Qt.NoFocus }
    Column {
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: root.height > Theme.fontSizeMedium * 9 ? Theme.spacingM : Theme.spacingXS
        Repeater {
            model: [{label: I18n.trFor("wellbeingInsights", "Today"), value: root.report ? root.now : null, ink: 0.88},
                    {label: root.mode === "elapsed" ? I18n.trFor("wellbeingInsights", "Yesterday by now") : I18n.trFor("wellbeingInsights", "Yesterday"), value: root.known ? root.before : null, ink: 0.42}]
            Item {
                id: line
                required property var modelData
                width: parent.width
                height: name.implicitHeight + 6
                Caption { id: name; text: line.modelData.label; color: Theme.withAlpha(root.contentColor, Ink.secondary); font.pixelSize: Theme.fontSizeSmall + 1 }
                StyledText { anchors.right: parent.right; anchors.baseline: name.baseline; text: Format.measurement(line.modelData.value, root.metric); color: root.contentColor; font.weight: Theme.fontWeightMedium; font.features: ({tnum: 1}); wrapMode: Text.NoWrap }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 3; radius: 1.5; color: Theme.withAlpha(root.contentColor, Ink.raised) }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width * (line.modelData.value ?? 0) / Math.max(1, root.now, root.before); height: 3; radius: 1.5; color: Theme.withAlpha(root.contentColor, line.modelData.ink); Behavior on width { Settle {} } }
            }
        }
    }
}
