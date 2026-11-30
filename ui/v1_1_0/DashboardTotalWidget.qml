// Today total widget; depends on the shared dashboard report and DMS card styling.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash.Overview
import "Presentation.js" as Format

Card {
    id: root
    property var controller: null
    property var report: null
    property string metric: "screen_time"
    title: I18n.trFor("wellbeingInsights", "Today's total")
    clickable: !!controller
    onClicked: controller?.openWindow()
    Column {
        width: parent.width
        spacing: Theme.spacingS
        StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", Format.metricLabel(root.metric)); color: root.mutedColor; elide: Text.ElideRight }
        StyledText { width: parent.width; text: Format.reportValue(root.report, "total"); color: root.contentColor; font.pixelSize: Theme.fontSizeXXLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
        DeltaBadge { metric: root.metric; delta: root.report?.total_delta; comparison: root.report?.comparison }
    }
}
