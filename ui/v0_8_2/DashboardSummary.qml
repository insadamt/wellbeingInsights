// Minimal Today dashboard; depends only on the shared Today snapshot and three lightweight app rows.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "Presentation.js" as Format

DashTabComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property var report: controller?.todaySnapshot ?? null
    readonly property var topApps: (report?.apps ?? []).filter(app => app.seconds > 0).slice(0, 3)
    implicitHeight: content.implicitHeight
    focusTarget: openButton
    onLiveChanged: if (live) controller?.refreshToday()
    onControllerChanged: if (live) controller?.refreshToday()
    Column {
        id: content
        width: Math.min(parent.width, 760)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spacingM
        Row {
            width: parent.width
            spacing: Theme.spacingS
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: "digital_wellbeing"; size: Theme.iconSizeLarge; color: Theme.primary }
            StyledText { width: parent.width - Theme.iconSizeLarge - openButton.width - parent.spacing * 2; anchors.verticalCenter: parent.verticalCenter; text: I18n.trFor(root.pluginId, "Today"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium }
            DActionButton { id: openButton; objectName: "wellbeingOpenInsights"; iconName: "open_in_new"; tooltipText: I18n.trFor(root.pluginId, "Open full insights"); onClicked: root.controller?.openWindow() }
        }
        DCard {
            width: parent.width
            height: totalBody.implicitHeight + Theme.spacingM * 2
            Column {
                id: totalBody
                width: parent.width
                spacing: Theme.spacingS
                StyledText { text: I18n.trFor(root.pluginId, "Screen time"); color: Theme.surfaceVariantText }
                Flow {
                    width: parent.width; spacing: Theme.spacingM
                    StyledText { text: root.report ? Format.compactDuration(root.report.current.total) : "—"; font.pixelSize: Theme.fontSizeXXLarge; font.weight: Theme.fontWeightMedium }
                    DeltaBadge { delta: root.report?.total_delta; comparison: root.report?.comparison }
                }
            }
        }
        StyledText { text: I18n.trFor(root.pluginId, "Most used apps"); color: Theme.surfaceVariantText; visible: root.topApps.length > 0 }
        Repeater {
            model: root.live ? root.topApps : []
            DashboardAppRow {
                required property var modelData
                required property int index
                width: content.width
                app: modelData
                comparison: root.report?.comparison
                firstInGroup: index === 0
                lastInGroup: index === root.topApps.length - 1
                onInspectRequested: appId => root.controller?.openWindow(appId)
            }
        }
        StyledText { width: parent.width; visible: !root.report || root.topApps.length === 0; text: root.report ? I18n.trFor(root.pluginId, "No app usage recorded today") : I18n.trFor(root.pluginId, "Loading saved history…"); color: Theme.surfaceVariantText; wrapMode: Text.WordWrap }
    }
}
