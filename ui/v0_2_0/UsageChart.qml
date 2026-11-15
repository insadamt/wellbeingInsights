// Responsive, focusable usage plot; depends on DMS surfaces and preaggregated daily/monthly buckets.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

DCard {
    id: root
    property string pluginId: "wellbeingInsights"
    property var buckets: []
    property string period: "day"
    property bool live: false
    property int highlightedIndex: -1
    readonly property real peak: Math.max(3600, ...buckets.map(bucket => bucket.seconds))
    readonly property real scaleMaximum: Math.ceil(peak / 3600) * 3600
    readonly property bool scrollable: (period === "custom" || period === "all") && buckets.length > 24
    readonly property var geometry: Format.chartGeometry(buckets.length, plot.width, scrollable, Theme.spacingXL * 2, Theme.spacingS)
    readonly property var highlighted: highlightedIndex >= 0 ? buckets[highlightedIndex] : null
    readonly property real plotHeight: Theme.fontSizeMedium * 10
    readonly property real axisHeight: Theme.fontSizeSmall * 2 + Theme.spacingM
    signal bucketActivated(var selection)
    title: I18n.trFor(pluginId, "Usage over time")
    implicitHeight: plotHeight + axisHeight + Theme.buttonHeightXS + pad * 2 + Theme.fontSizeMedium + Theme.spacingM * 2
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    onBucketsChanged: highlightedIndex = -1
    onLiveChanged: { if (!live) highlightedIndex = -1; }

    Column {
        width: parent.width
        spacing: Theme.spacingS
        Row {
            width: parent.width
            height: Theme.buttonHeightXS
            spacing: Theme.spacingS
            DIcon { anchors.verticalCenter: parent.verticalCenter; name: "bar_chart"; size: Theme.iconSizeMedium; color: root.accentColor }
            StyledText {
                width: parent.width - Theme.iconSizeMedium - Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter
                text: root.highlighted ? Format.periodLabel({start: Format.bucketSelection(root.highlighted).anchor, end: Format.bucketSelection(root.highlighted).anchor}, root.highlighted.date.length === 7 ? "month" : "day", Qt.locale()) + " · " + Format.compactDuration(root.highlighted.seconds) : I18n.trFor(root.pluginId, "Select a bar to explore")
                color: root.mutedColor
                font.pixelSize: Theme.fontSizeSmall
                elide: Text.ElideRight
            }
        }

        Item {
            width: parent.width
            height: root.plotHeight + root.axisHeight
            Column {
                width: Theme.fontSizeSmall * 4
                height: root.plotHeight
                Repeater {
                    model: 3
                    StyledText {
                        required property int index
                        width: parent.width
                        height: root.plotHeight / 2
                        text: Format.compactDuration(root.scaleMaximum * (1 - index / 2))
                        color: root.mutedColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }
            Item {
                anchors.left: parent.left
                anchors.leftMargin: Theme.fontSizeSmall * 4
                anchors.right: parent.right
                height: root.plotHeight
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        y: index * root.plotHeight / 2
                        width: parent.width
                        height: Theme.outlineWidth
                        color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus)
                    }
                }
            }
            DFlickable {
                id: plot
                anchors.left: parent.left
                anchors.leftMargin: Theme.fontSizeSmall * 4
                anchors.right: parent.right
                height: parent.height
                horizontal: true
                contentWidth: root.geometry.width
                contentHeight: height
                clip: true
                fadeEdges: root.scrollable
                showScrollBar: root.scrollable
                enabled: root.live
                Item {
                    width: plot.contentWidth
                    height: plot.height
                    Repeater {
                        id: bars
                        model: root.live ? root.buckets : []
                        DActionButton {
                            id: bar
                            required property var modelData
                            required property int index
                            readonly property bool activeBar: hovered || activeFocus || root.highlightedIndex === index
                            readonly property bool todayBar: modelData.date === Format.dateKey(new Date()) || modelData.date === Format.dateKey(new Date()).slice(0, 7)
                            x: index * root.geometry.slot
                            width: root.geometry.slot
                            height: root.plotHeight
                            enabled: root.live && Format.validSelection(Format.bucketSelection(modelData), Format.dateKey(new Date()))
                            circular: false
                            backgroundColor: "transparent"
                            tooltipText: modelData.date + " · " + Format.compactDuration(modelData.seconds)
                            Accessible.name: tooltipText
                            onEntered: root.highlightedIndex = index
                            onActiveFocusChanged: {
                                if (activeFocus) {
                                    root.highlightedIndex = index;
                                    plot.contentX = Math.max(0, Math.min(plot.contentWidth - plot.width, x - plot.width / 2));
                                }
                            }
                            Keys.onLeftPressed: if (index > 0) bars.itemAt(index - 1).forceActiveFocus()
                            Keys.onRightPressed: if (index + 1 < root.buckets.length) bars.itemAt(index + 1).forceActiveFocus()
                            onClicked: root.bucketActivated(Format.bucketSelection(modelData))
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(root.geometry.bar, Theme.spacingXL * 2)
                                height: bar.modelData.seconds > 0 ? Math.max(Theme.spacingXS, root.plotHeight * bar.modelData.seconds / root.scaleMaximum) : Theme.outlineWidth
                                radius: Math.min(Theme.spacingS, width / 2)
                                color: bar.activeBar || bar.todayBar ? Theme.primary : Theme.withAlpha(Theme.primary, 0.55)
                                border.width: bar.activeBar ? Theme.outlineWidth : 0
                                border.color: Theme.onPrimary
                            }
                            StyledText {
                                anchors.top: parent.bottom
                                anchors.topMargin: Theme.spacingS
                                x: Math.max(-bar.x, Math.min(bar.width / 2 - implicitWidth / 2, plot.contentWidth - bar.x - implicitWidth))
                                visible: bar.index % Math.max(1, Math.ceil(root.buckets.length / 7)) === 0 || bar.index === root.buckets.length - 1
                                text: bar.modelData.date.length === 7 ? Format.parseDate(bar.modelData.date + "-01").toLocaleDateString(Qt.locale(), "MMM") : String(Number(bar.modelData.date.slice(-2)))
                                font.pixelSize: Theme.fontSizeSmall
                                color: bar.todayBar ? Theme.primary : root.mutedColor
                            }
                        }
                    }
                }
            }
        }
    }
}
