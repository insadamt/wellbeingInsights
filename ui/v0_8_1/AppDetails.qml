// Responsive app detail content; depends on app_query reports, shared chart, and DMS icons.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates

DCard {
    id: root
    property string appId: ""
    property var report: null
    property bool loading: false
    property bool live: false
    signal closeRequested()
    signal periodRequested(var selection)
    signal mergeRequested(string appId)
    function focusBack() { backButton.forceActiveFocus(); }
    ReportTransition { id: transition; incoming: root.report; live: root.live }
    DFlickable {
        id: scroll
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
                StyledText { width: parent.width - Theme.buttonHeightXS - Theme.iconSizeLarge - Theme.spacingS * 2; anchors.verticalCenter: parent.verticalCenter; text: root.report?.app?.name ?? root.appId; font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
            }
            DButton { text: I18n.trFor("wellbeingInsights", "Treat as the same app…"); iconName: "merge"; variant: "text"; enabled: !!root.report?.app; onClicked: root.mergeRequested(root.report.app.canonical_id) }
            StyledText {
                width: parent.width
                text: transition.displayed ? Dates.periodLabel(transition.displayed.current, transition.displayed.period, Qt.locale()) : ""
                color: Theme.surfaceVariantText
                wrapMode: Text.WordWrap
            }
            Row {
                visible: root.loading
                spacing: Theme.spacingS
                DSpinner { width: Theme.iconSizeSmall; height: width; running: root.live && root.loading }
                StyledText { text: I18n.trFor("wellbeingInsights", "Loading statistics…"); color: Theme.surfaceVariantText }
            }
            Column {
                width: parent.width
                spacing: Theme.spacingM
                opacity: transition.contentOpacity * (root.loading ? 0.65 : 1)
                StatisticsCards { width: parent.width; report: transition.displayed; appMode: true }
                Loader {
                    width: parent.width; height: active ? implicitHeight : 0
                    active: root.live && !!transition.displayed && transition.displayed.period !== "day"
                    visible: active
                    sourceComponent: UsageChart {
                        live: root.live && !root.loading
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
