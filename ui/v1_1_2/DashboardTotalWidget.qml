// Today total widget; depends on the shared dashboard report and DMS card styling.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

DashboardWidgetCard {
    id: root
    property var controller: null
    property var report: null
    property string metric: "screen_time"
    title: I18n.trFor("wellbeingInsights", "Today's total")
    clickable: !!controller
    onClicked: controller?.openWindow()
    Column {
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingXS
        StyledText { width: parent.width; text: Format.reportValue(root.report, "total"); color: root.contentColor; font.pixelSize: Math.min(Theme.fontSizeXXLarge, Math.max(Theme.fontSizeLarge, parent.parent.height * 0.7)); font.weight: Theme.fontWeightMedium; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        StyledText { width: parent.width; visible: parent.parent.height >= Theme.fontSizeXXLarge + Theme.fontSizeMedium + Theme.spacingXS * 2; text: I18n.trFor("wellbeingInsights", Format.metricLabel(root.metric)); color: root.mutedColor; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        DeltaBadge { visible: parent.parent.height >= implicitHeight + Theme.fontSizeXXLarge + Theme.fontSizeMedium + Theme.spacingXS * 2; metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison }
    }
}
