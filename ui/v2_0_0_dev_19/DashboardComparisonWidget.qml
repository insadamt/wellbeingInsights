// Yesterday comparison widget with proportional visual bars and coverage metadata.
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
    readonly property real todayValue: root.report?.current?.total ?? 0
    readonly property real prevValue: root.report?.comparison?.available ? (root.report?.previous?.total ?? 0) : 0
    readonly property real barMax: Math.max(1, todayValue, prevValue)
    title: I18n.trFor("wellbeingInsights", "Activity comparison")
    clickable: !!controller
    onClicked: controller?.openWindow()
    Column {
        width: parent.width
        spacing: Theme.spacingS
        Row {
            width: parent.width
            spacing: Theme.spacingM
            Column {
                width: Math.max(0, (parent.width - parent.spacing) / 2)
                spacing: 2
                StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", "Today"); color: root.mutedColor; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight }
                StyledText { width: parent.width; text: Format.reportValue(root.report, "total"); font.pixelSize: root.tall ? Theme.fontSizeXXLarge : Theme.fontSizeLarge; minimumPixelSize: Theme.fontSizeMedium; fontSizeMode: Text.HorizontalFit; font.weight: Theme.fontWeightMedium; color: root.contentColor; elide: Text.ElideRight; wrapMode: Text.NoWrap }
                Rectangle {
                    visible: root.tall
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Theme.withAlpha(Theme.outline, 0.16)
                    Rectangle {
                        width: root.todayValue > 0 ? Math.max(4, parent.width * root.todayValue / root.barMax) : 0
                        height: parent.height
                        radius: 2
                        color: root.accentColor
                    }
                }
            }
            Column {
                width: Math.max(0, (parent.width - parent.spacing) / 2)
                spacing: 2
                StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", "Yesterday"); color: root.mutedColor; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight }
                StyledText { width: parent.width; text: root.report?.comparison?.available ? Format.measurement(root.report.previous?.total, root.metric) : "—"; font.pixelSize: root.tall ? Theme.fontSizeXXLarge : Theme.fontSizeLarge; minimumPixelSize: Theme.fontSizeMedium; fontSizeMode: Text.HorizontalFit; font.weight: Theme.fontWeightMedium; color: root.contentColor; elide: Text.ElideRight; wrapMode: Text.NoWrap }
                Rectangle {
                    visible: root.tall && !!root.report?.comparison?.available
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Theme.withAlpha(Theme.outline, 0.16)
                    Rectangle {
                        width: root.prevValue > 0 ? Math.max(4, parent.width * root.prevValue / root.barMax) : 0
                        height: parent.height
                        radius: 2
                        color: Theme.withAlpha(root.contentColor, 0.45)
                    }
                }
            }
        }
        DeltaBadge { visible: root.tall && parent.parent.height >= implicitHeight + Theme.fontSizeXXLarge + Theme.fontSizeMedium + Theme.spacingS * 2; metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison; period: root.report?.period ?? "day" }
    }
}
