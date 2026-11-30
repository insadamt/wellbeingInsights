// DMS overview shortcut for today's screen time; depends on the shared live Today snapshot.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "ui/v1_1_4/Presentation.js" as Format

DashCardComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property var report: controller?.todaySnapshot ?? null
    title: I18n.trFor(pluginId, "Screen time")
    Accessible.description: I18n.trFor(pluginId, "Open insights")
    clickable: true
    opensTab: false
    onClicked: controller?.openWindow()
    clipContent: true
    onLiveChanged: if (live) controller?.refreshToday()
    onControllerChanged: if (live) controller?.refreshToday()
    Row {
        width: parent.width
        spacing: Theme.spacingS
        DIcon { anchors.verticalCenter: parent.verticalCenter; name: "schedule"; size: Theme.iconSizeMedium; color: root.contentColor }
        StyledText {
            width: Math.max(0, parent.width - Theme.iconSizeMedium * 2 - Theme.spacingS * 2)
            text: Format.reportValue(root.report, "total")
            font.pixelSize: Theme.fontSizeXXLarge
            font.weight: Theme.fontWeightMedium
            color: root.contentColor
            elide: Text.ElideRight
        }
        DIcon { anchors.verticalCenter: parent.verticalCenter; name: "open_in_new"; size: Theme.iconSizeMedium; color: root.mutedColor }
    }
}
