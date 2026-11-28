// Expressive overview summary with app icons; depends on DMS card roles and the archive daemon.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import "ui/v1_0_3" as UI
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "ui/v1_0_3/Presentation.js" as Format

DashCardComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property var report: controller?.todaySnapshot ?? null
    readonly property real summaryHeight: totalRow.implicitHeight + (comparisonLine.visible ? comparisonLine.height + Theme.spacingS : 0) + Theme.spacingS
    readonly property int visibleAppCount: Math.max(0, Math.min(3, Math.floor((height - pad * 2 - Theme.fontSizeMedium - summaryHeight) / (Theme.iconSize + Theme.spacingS))))
    title: I18n.trFor(pluginId, "Screen time")
    Accessible.description: I18n.trFor(pluginId, "Open insights")
    color: Theme.surfaceContainerHigh
    clickable: true
    opensTab: false
    onClicked: controller?.openWindow()
    clipContent: true
    onLiveChanged: { if (live) controller?.refreshToday(); }

    Column {
        width: parent.width
        spacing: Theme.spacingS
        Row {
            id: totalRow
            width: parent.width
            spacing: Theme.spacingS
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: "schedule"; size: Theme.iconSizeMedium; color: root.contentColor }
            StyledText {
                width: Math.max(0, parent.width - Theme.iconSizeMedium * 2 - Theme.spacingS * 2)
                text: Format.compactDuration(root.report?.current.total)
                font.pixelSize: Theme.fontSizeXXLarge
                font.weight: Theme.fontWeightMedium
                color: root.contentColor
                elide: Text.ElideRight
            }
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: "open_in_new"; size: Theme.iconSizeMedium; color: root.mutedColor }
        }
        UI.ComparisonLine { id: comparisonLine; width: parent.width; visible: text !== ""; delta: root.report?.total_delta; comparison: root.report?.comparison }
        Repeater {
            model: root.live ? (root.report?.apps ?? []).filter(app => app.seconds > 0).slice(0, root.visibleAppCount) : []
            Row {
                id: appRow
                required property var modelData
                width: parent.width
                height: Theme.iconSize
                spacing: Theme.spacingS
                UI.ArchivedAppIcon { app: appRow.modelData; iconSize: Theme.iconSize }
                StyledText {
                    width: parent.width - Theme.iconSize - appDuration.implicitWidth - Theme.spacingS * 2
                    anchors.verticalCenter: parent.verticalCenter
                    text: appRow.modelData.name ?? WellbeingService.appName(appRow.modelData.id)
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.contentColor
                    elide: Text.ElideRight
                }
                StyledText {
                    id: appDuration
                    anchors.verticalCenter: parent.verticalCenter
                    text: Format.compactDuration(appRow.modelData.seconds)
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.mutedColor
                }
            }
        }
    }
}
