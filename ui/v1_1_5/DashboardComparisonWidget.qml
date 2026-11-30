// Yesterday comparison widget; depends on the shared Today report and its coverage metadata.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash
import qs.Modules.DDash.Overview
import "Presentation.js" as Format

Card {
    id: root
    objectName: "wellbeingComparisonWidget"
    property var controller: null
    property var report: null
    property string metric: "screen_time"
    readonly property bool tall: height >= DashMetrics.gridRowUnit * 2
    title: I18n.trFor("wellbeingInsights", "Activity comparison")
    clickable: !!controller
    onClicked: controller?.openWindow()
    Column {
        width: parent.width
        spacing: Theme.spacingXS
        Row {
            width: parent.width
            spacing: Theme.spacingM
            Column {
                width: Math.max(0, (parent.width - parent.spacing) / 2)
                StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", "Today"); color: root.mutedColor; elide: Text.ElideRight }
                StyledText { width: parent.width; text: Format.reportValue(root.report, "total"); font.pixelSize: root.tall ? Theme.fontSizeXXLarge : Theme.fontSizeLarge; minimumPixelSize: Theme.fontSizeMedium; fontSizeMode: Text.HorizontalFit; font.weight: Theme.fontWeightMedium; color: root.contentColor; elide: Text.ElideRight; wrapMode: Text.NoWrap }
            }
            Column {
                width: Math.max(0, (parent.width - parent.spacing) / 2)
                StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", "Yesterday"); color: root.mutedColor; elide: Text.ElideRight }
                StyledText { width: parent.width; text: root.report?.comparison?.available ? Format.measurement(root.report.previous?.total, root.metric) : "—"; font.pixelSize: root.tall ? Theme.fontSizeXXLarge : Theme.fontSizeLarge; minimumPixelSize: Theme.fontSizeMedium; fontSizeMode: Text.HorizontalFit; font.weight: Theme.fontWeightMedium; color: root.contentColor; elide: Text.ElideRight; wrapMode: Text.NoWrap }
            }
        }
        DeltaBadge { visible: root.tall && parent.parent.height >= implicitHeight + Theme.fontSizeXXLarge + Theme.fontSizeMedium + Theme.spacingXS * 2; metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison }
    }
}
