// Full-page app statistics and history; depends on app_query reports, shared chart, and DMS icons.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates

DCard {
    id: root
    objectName: "wellbeingAppDetails"
    property string appId: ""
    property var report: null
    property bool loading: false
    property bool live: false
    onAppIdChanged: scroll.contentY = 0
    signal closeRequested()
    signal periodRequested(var selection)
    signal mergeRequested(string appId)
    function focusBack() { backButton.forceActiveFocus(); }
    ReportTransition { id: transition; incoming: root.report; live: root.live }
    DFlickable {
        id: scroll
        objectName: "wellbeingDetailScroll"
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: true
        Column {
            id: content
            width: parent.width
            spacing: Theme.spacingM
            Row {
                width: parent.width
                spacing: Theme.spacingS
                DActionButton { id: backButton; iconName: "arrow_back"; tooltipText: I18n.trFor("wellbeingInsights", "Back to apps"); onClicked: root.closeRequested() }
                ArchivedAppIcon { app: root.report?.app ?? ({id: root.appId}); iconSize: Theme.iconSizeLarge }
                StyledText { width: Math.max(0, parent.width - backButton.width - mergeButton.width - Theme.iconSizeLarge - Theme.spacingS * 3); anchors.verticalCenter: parent.verticalCenter; text: root.report?.app?.name ?? root.appId; font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
                DActionButton { id: mergeButton; iconName: "merge"; tooltipText: I18n.trFor("wellbeingInsights", "Combine with another app"); enabled: !!root.report?.app; onClicked: root.mergeRequested(root.report.app.canonical_id) }
            }
            Row {
                height: Theme.iconSizeSmall
                opacity: root.loading ? 1 : 0
                spacing: Theme.spacingS
                DSpinner { width: Theme.iconSizeSmall; height: width; running: root.live && root.loading }
                StyledText { text: I18n.trFor("wellbeingInsights", "Loading statistics…"); color: Theme.surfaceVariantText }
            }
            Column {
                width: parent.width
                spacing: Theme.spacingM
                opacity: transition.contentOpacity
                StatisticsCards { width: parent.width; report: transition.displayed; appMode: true }
                Loader {
                    width: parent.width; height: active ? implicitHeight : 0
                    active: !!transition.displayed && transition.displayed.period !== "day"
                    visible: active
                    sourceComponent: UsageChart {
                        live: root.live
                        period: transition.displayed?.period ?? "day"
                        buckets: Dates.chartBuckets(transition.displayed)
                        scrollHost: scroll
                        onBucketActivated: next => root.periodRequested(next)
                    }
                }
            }
        }
    }
}
