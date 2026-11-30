// Today dashboard with a scrollable app list; depends on shared Today totals, bounded app pages and DMS controls.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "Presentation.js" as Format

DashTabComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property string metric: controller?.metric ?? "screen_time"
    readonly property var report: controller?.dashboardSnapshot ?? null
    implicitHeight: content.implicitHeight
    focusTarget: openButton
    onLiveChanged: if (live) controller?.refreshDashboard()
    onControllerChanged: if (live) controller?.refreshDashboard()
    onMetricChanged: if (live) controller?.refreshDashboard()
    Connections {
        target: root.controller
        enabled: root.live && root.metric !== "screen_time"
        function onActivityChanged() { root.controller.refreshDashboard(); }
        function onArchiveChanged() { root.controller.refreshDashboard(); }
        function onCurrentDateChanged() { Qt.callLater(() => { if (root.live) root.controller?.refreshDashboard(); }); }
    }
    Column {
        id: content
        width: Math.min(parent.width, Theme.fontSizeMedium * 54)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spacingM
        Row {
            width: parent.width
            spacing: Theme.spacingS
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: "digital_wellbeing"; size: Theme.iconSizeLarge; color: Theme.surfaceText }
            StyledText { width: Math.max(0, parent.width - Theme.iconSizeLarge - openButton.width - parent.spacing * 2); anchors.verticalCenter: parent.verticalCenter; text: I18n.trFor(root.pluginId, "Today"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
            DButton {
                id: openButton
                objectName: "wellbeingOpenInsights"
                text: I18n.trFor(root.pluginId, "Open insights")
                iconName: "open_in_new"
                variant: "tonal"
                maximumWidth: parent.width * 0.65
                wrapText: true
                enabled: !!root.controller
                onClicked: root.controller.openWindow()
            }
        }
        DCard {
            width: parent.width
            height: totalBody.implicitHeight + Theme.spacingM * 2
            Column {
                id: totalBody
                width: parent.width
                spacing: Theme.spacingS
                StyledText { text: I18n.trFor(root.pluginId, Format.metricLabel(root.metric)); color: Theme.surfaceVariantText }
                Flow {
                    width: parent.width; spacing: Theme.spacingM
                    StyledText { text: Format.reportValue(root.report, "total"); color: Theme.surfaceText; font.pixelSize: Theme.fontSizeXXLarge; font.weight: Theme.fontWeightMedium }
                    DeltaBadge { metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison }
                }
            }
        }
        Row {
            width: parent.width
            spacing: Theme.spacingS
            StyledText { text: I18n.trFor(root.pluginId, root.metric === "screen_time" ? "Apps used today" : "Apps today"); font.weight: Theme.fontWeightMedium }
            StyledText { text: String(cache.total); color: Theme.surfaceVariantText }
        }
        DListView {
            id: appList
            objectName: "wellbeingTodayApps"
            width: parent.width
            height: cache.total ? Math.min(Theme.fontSizeMedium * 30,
                Math.max(contentHeight, Theme.iconSizeLarge + Theme.spacingM * 2)) : 0
            clip: true
            spacing: Theme.spacingXS
            model: cache.total
            reuseItems: true
            fadeInitialRows: false
            delegate: DashboardAppRow {
                id: appRow
                required property int index
                property bool pooled: false
                width: appList.width
                app: cache.row(index) ?? ({id: "", name: I18n.trFor(root.pluginId, "Loading…"), seconds: 0, share: 0})
                metric: root.metric
                enabled: !!cache.row(index)
                firstInGroup: index === 0
                lastInGroup: index === cache.total - 1
                Component.onCompleted: cache.requestRow(index)
                onIndexChanged: if (!pooled) cache.requestRow(index)
                ListView.onPooled: pooled = true
                ListView.onReused: { pooled = false; cache.requestRow(index); }
                Connections {
                    target: cache
                    function onPagesChanged() {
                        Qt.callLater(() => { if (root.live && !appRow.pooled && appRow.visible) cache.requestRow(appRow.index); });
                    }
                }
                onInspectRequested: appId => root.controller?.openWindow(appId)
            }
        }
        StyledText { width: parent.width; visible: !root.report || cache.total === 0; text: root.report ? I18n.trFor(root.pluginId, root.metric === "screen_time" ? "No app usage recorded today" : root.report.current.observed_days ? "No activity recorded today" : "No tracking data for today") : I18n.trFor(root.pluginId, "Loading saved history…"); color: Theme.surfaceVariantText; wrapMode: Text.WordWrap }
    }
    AppPageCache {
        id: cache
        controller: root.controller
        selection: ({kind: "day", anchor: root.report?.current.start ?? root.controller?.currentDate})
        report: root.report
        live: root.live
        currentOnly: true
        resultPrefix: "dashboardPage"
    }
}
