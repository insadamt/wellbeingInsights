// Yesterday comparison widget; depends on the shared Today report and its coverage metadata.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

DashboardWidgetCard {
    id: root
    objectName: "wellbeingComparisonWidget"
    property var controller: null
    property var report: null
    property string metric: "screen_time"
    title: I18n.trFor("wellbeingInsights", "Activity comparison")
    clickable: !!controller
    onClicked: controller?.openWindow()
    Column {
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingXS
        Row {
            width: parent.width
            spacing: Theme.spacingM
            Column {
                width: Math.max(0, (parent.width - parent.spacing) / 2)
                StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", "Today"); color: root.mutedColor; elide: Text.ElideRight }
                StyledText { width: parent.width; text: Format.reportValue(root.report, "total"); font.pixelSize: Theme.fontSizeLarge; color: root.contentColor; elide: Text.ElideRight }
            }
            Column {
                width: Math.max(0, (parent.width - parent.spacing) / 2)
                StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", "Yesterday"); color: root.mutedColor; elide: Text.ElideRight }
                StyledText { width: parent.width; text: root.report?.comparison?.available ? Format.measurement(root.report.previous?.total, root.metric) : "—"; font.pixelSize: Theme.fontSizeLarge; color: root.contentColor; elide: Text.ElideRight }
            }
        }
        DeltaBadge { visible: parent.parent.height >= implicitHeight + Theme.fontSizeLarge + Theme.fontSizeMedium + Theme.spacingXS; metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison }
    }
}
