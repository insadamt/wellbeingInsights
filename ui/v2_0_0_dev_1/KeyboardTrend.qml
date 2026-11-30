// Plots keyboard totals with a bounded horizontal viewport and explicit gaps for missing coverage.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DCard {
    id: root
    property var points: []
    readonly property real peak: Math.max(1, ...points.map(point => point.value ?? 0))
    implicitHeight: Theme.fontSizeMedium * 9 + pad * 2

    Column {
        width: parent.width
        height: parent.height
        spacing: Theme.spacingS
        StyledText {
            id: title
            text: I18n.trFor("wellbeingInsights", "Activity over time")
            color: root.contentColor
            font.weight: Theme.fontWeightMedium
        }
        ListView {
            id: graph
            width: parent.width
            height: Math.max(0, parent.height - title.implicitHeight - parent.spacing)
            clip: true
            orientation: ListView.Horizontal
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: true
            activeFocusOnTab: count > 0
            model: root.points
            Accessible.name: title.text
            delegate: Item {
                id: tick
                required property var modelData
                required property int index
                readonly property bool measured: modelData.value !== null
                readonly property string description: modelData.label + " · " + (measured
                    ? Number(modelData.value).toLocaleString(Qt.locale(), "f", 0) : I18n.trFor("wellbeingInsights", "No data"))
                Accessible.name: description
                width: Math.max(20, graph.width / Math.max(1, graph.count))
                height: graph.height
                Rectangle {
                    x: 3
                    width: Math.max(1, parent.width - 6)
                    height: tick.measured ? Math.max(2, (parent.height - 25) * tick.modelData.value / root.peak) : 0
                    anchors.bottom: axis.top
                    anchors.bottomMargin: 4
                    radius: 2
                    color: root.accentColor
                }
                StyledText {
                    id: axis
                    anchors.bottom: parent.bottom
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: tick.modelData.label.length > 5 ? tick.modelData.label.slice(-2) : tick.modelData.label
                    opacity: tick.index % Math.ceil(42 / parent.width) === 0 ? 1 : 0
                    font.pixelSize: Theme.fontSizeSmall - 2
                    color: root.mutedColor
                    elide: Text.ElideRight
                }
                DTooltipV2 { id: tip }
                HoverHandler { onHoveredChanged: if (hovered) tip.show(tick.description, tick, 0, 0, "top"); else tip.hide() }
                Connections {
                    target: graph
                    function onCurrentIndexChanged() { if (graph.activeFocus && graph.currentIndex === tick.index) tip.show(tick.description, tick, 0, 0, "top"); else tip.hide(); }
                    function onActiveFocusChanged() { if (graph.activeFocus && graph.currentIndex === tick.index) tip.show(tick.description, tick, 0, 0, "top"); else tip.hide(); }
                }
            }
        }
    }
}
