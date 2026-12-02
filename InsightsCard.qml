// DMS overview shortcut for today's screen time; depends on the shared live Today snapshot.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash
import qs.Modules.Plugins
import "ui/v2_0_0_dev_12/Presentation.js" as Format

DashCardComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property var report: controller?.todaySnapshot ?? null
    readonly property bool tallCard: height >= DashMetrics.gridRowUnit * 2
    title: I18n.trFor(pluginId, "Screen time")
    Accessible.description: I18n.trFor(pluginId, "Open insights")
    clickable: true
    opensTab: false
    onClicked: controller?.openWindow()
    clipContent: true
    onLiveChanged: if (live) controller?.refreshToday()
    onControllerChanged: if (live) controller?.refreshToday()

    Column {
        width: parent.width
        anchors.verticalCenter: root.tallCard ? parent.verticalCenter : undefined
        anchors.bottom: root.tallCard ? undefined : parent.bottom
        spacing: Theme.spacingXS
        StyledText {
            visible: root.tallCard
            text: I18n.trFor(root.pluginId, "Today")
            color: root.mutedColor
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Theme.fontWeightMedium
        }
        Row {
            width: parent.width
            spacing: Theme.spacingS
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: "schedule"; size: Theme.iconSizeMedium; color: Theme.primary }
            StyledText {
                width: Math.max(0, parent.width - Theme.iconSizeMedium * 2 - Theme.spacingS * 2)
                anchors.verticalCenter: parent.verticalCenter
                text: Format.reportValue(root.report, "total")
                font.pixelSize: root.width >= DashMetrics.gridRowUnit * 2 && root.tallCard ? Theme.fontSizeDisplay : root.width >= DashMetrics.gridRowUnit * 2 ? Theme.fontSizeXXLarge : DashMetrics.tileValueSizeCompact
                minimumPixelSize: Theme.fontSizeLarge
                fontSizeMode: Text.HorizontalFit
                font.weight: Theme.fontWeightMedium
                color: root.contentColor
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
            }
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: "open_in_new"; size: Theme.iconSizeMedium; color: root.mutedColor }
        }
    }
}
