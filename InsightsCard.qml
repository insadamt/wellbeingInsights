// Card on DMS's overview: today's screen time with its fair change, and the apps it went to when there is room.
// Depends on the shared live snapshot of today and the app's own number, change and icon parts.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash
import qs.Modules.Plugins
import "ui/v2_0_0_dev_41" as UI
import "ui/v2_0_0_dev_41/Comparison.js" as Comparison
import "ui/v2_0_0_dev_41/Presentation.js" as Format
import "ui/v2_0_0_dev_41/Sources.js" as Sources

DashCardComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property var report: controller?.todaySnapshot ?? null
    readonly property bool tallCard: height >= DashMetrics.gridRowUnit * 1.8
    readonly property string comparison: Comparison.phrase(text => I18n.trFor(root.pluginId, text), report?.comparison_basis, "day",
        report?.comparison?.available ? Format.compactDuration(report.previous?.total) : "")
    title: I18n.trFor(pluginId, "Screen time")
    Accessible.description: I18n.trFor(pluginId, "Open Digital Activity")
    clickable: true
    opensTab: false
    onClicked: controller?.openWindow()
    clipContent: true
    onLiveChanged: if (live) controller?.refreshToday()
    onControllerChanged: if (live) controller?.refreshToday()

    UI.RollingText {
        id: figure
        objectName: "wellbeingCardValue"
        y: root.tallCard ? 0 : parent.height - height
        width: Math.min(implicitWidth, parent.width - (root.tallCard ? 0 : change.width + Theme.spacingS))
        height: implicitHeight
        text: Format.reportValue(root.report, "total")
        value: root.report?.current?.total ?? 0
        color: root.contentColor
        pixelSize: root.tallCard ? Theme.fontSizeXXLarge * 1.2 : DashMetrics.tileValueSizeCompact
    }
    UI.Change {
        id: change
        visible: known && Comparison.hasPercent(root.report?.comparison_basis, "day")
        anchors.right: root.tallCard ? undefined : parent.right
        y: root.tallCard ? figure.height : figure.y + (figure.height - height) / 2 + 2
        delta: root.report?.total_delta ?? null
        exact: root.comparison
        focusPolicy: Qt.NoFocus
    }
    UI.Caption { visible: root.tallCard; x: change.visible ? change.width + Theme.spacingXS : 0; y: figure.height; width: Math.max(0, parent.width - x); text: root.comparison }
    Column {
        id: apps
        visible: root.tallCard
        y: figure.height + Theme.fontSizeSmall + Theme.spacingM
        width: parent.width
        spacing: Theme.spacingXS
        Repeater {
            model: root.tallCard ? (root.report?.apps ?? []).filter(app => app.seconds > 0).slice(0, Math.max(0, Math.floor((root.height - root.pad * 2 - Theme.fontSizeMedium * 1.6 - apps.y) / (Theme.iconSizeMedium + Theme.spacingXS)))) : []
            Item {
                id: line
                required property var modelData
                width: apps.width
                height: Theme.iconSizeMedium
                UI.ArchivedAppIcon { id: icon; app: line.modelData; iconSize: Theme.iconSizeMedium; anchors.verticalCenter: parent.verticalCenter }
                StyledText { anchors.left: icon.right; anchors.leftMargin: Theme.spacingS; anchors.right: time.left; anchors.rightMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter; text: Sources.title(line.modelData); textFormat: Text.PlainText; color: root.contentColor; font.pixelSize: Theme.fontSizeSmall + 1; wrapMode: Text.NoWrap }
                StyledText { id: time; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: Format.compactDuration(line.modelData.seconds); color: root.contentColor; font.pixelSize: Theme.fontSizeSmall + 1; font.features: ({tnum: 1}); wrapMode: Text.NoWrap }
            }
        }
    }
}
