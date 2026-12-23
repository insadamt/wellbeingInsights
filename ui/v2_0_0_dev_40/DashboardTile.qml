// One figure of today on the dashboard: the number, its fair change, and its hours or recent days when there is room.
// A click opens the page the figure comes from. Depends on DMS's dashboard card, Comparison.js and Bars.qml.
import QtQuick
import qs.Common
import qs.Modules.DDash
import qs.Modules.DDash.Overview
import "Comparison.js" as Comparison

Card {
    id: root
    property var controller: null
    property string page: ""
    property string label: ""
    property string value: "—"
    property real number: 0
    property var delta: null
    property string exact: ""
    property var basis: null
    property string previous: ""
    property var bars: []
    property var ghost: []
    property int current: -1
    readonly property bool tall: height >= DashMetrics.gridRowUnit * 1.8
    readonly property bool fair: Comparison.hasPercent(basis, "day")
    readonly property string comparison: Comparison.phrase(text => I18n.trFor("wellbeingInsights", text), basis, "day", previous)
    clickable: !!controller
    clipContent: true
    Accessible.name: label + ", " + value
    Accessible.description: I18n.trFor("wellbeingInsights", "Open this page")
    onClicked: controller.openWindow("", page)

    TileHead { id: head; title: root.label; ink: root.contentColor }
    RollingText {
        id: figure
        objectName: "wellbeingMetricValue"
        anchors.left: parent.left
        y: root.tall ? head.height + Theme.spacingXS : parent.height - height
        width: Math.min(implicitWidth, parent.width - (root.tall ? 0 : change.width + Theme.spacingS))
        height: implicitHeight
        text: root.value
        value: root.number
        color: root.contentColor
        pixelSize: root.tall ? Theme.fontSizeXXLarge * 1.2 : DashMetrics.tileValueSizeCompact
    }
    Change {
        id: change
        visible: known && root.fair
        anchors.left: root.tall ? parent.left : undefined
        anchors.right: root.tall ? undefined : parent.right
        y: root.tall ? figure.y + figure.height : figure.y + (figure.height - height) / 2 + 2
        delta: root.delta
        exact: root.exact || root.comparison
        focusPolicy: Qt.NoFocus
    }
    Caption {
        id: compared
        visible: root.tall && text !== "" && plot.y + Theme.fontSizeMedium * 2 < root.height
        anchors.left: change.visible ? change.right : parent.left
        anchors.leftMargin: change.visible ? Theme.spacingXS : 0
        anchors.right: parent.right
        y: figure.y + figure.height
        text: root.comparison
    }
    Caption {
        // Without a fair percentage a small tile still says what yesterday was.
        visible: !root.tall && !change.visible && root.previous !== "" && figure.width + implicitWidth + Theme.spacingS <= parent.width
        anchors.right: parent.right
        y: figure.y + (figure.height - height) / 2 + 2
        text: I18n.trFor("wellbeingInsights", "%1 yesterday").arg(root.previous)
    }
    Bars {
        id: plot
        visible: root.tall && height > Theme.fontSizeMedium * 1.6 && root.bars.length > 0
        y: figure.y + figure.height + Theme.fontSizeSmall + Theme.spacingM
        width: parent.width
        height: Math.max(0, parent.height - y)
        values: root.bars
        ghost: root.ghost
        current: root.current
        ink: root.contentColor
        ground: root.color
        rounding: 3
    }
}
