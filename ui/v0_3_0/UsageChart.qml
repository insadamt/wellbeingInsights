// Event-driven rounded line chart with real calendar gaps; depends on DMS widgets and monotone Curve helpers.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format
import "Curve.js" as Curve

DCard {
    id: root
    property string pluginId: "wellbeingInsights"
    property var buckets: []
    property string period: "week"
    property bool live: false
    property int highlightedIndex: -1
    readonly property real scaleMaximum: Math.max(3600, Math.ceil(Math.max(0, ...buckets.map(bucket => bucket.seconds)) / 3600) * 3600)
    readonly property bool scrollable: (period === "custom" || period === "all") && buckets.length > 24
    readonly property real plotHeight: Theme.fontSizeMedium * 9
    readonly property real pointPadding: Theme.spacingS
    readonly property real chartWidth: Math.max(plot?.width ?? 0, scrollable ? buckets.length * Theme.spacingXL * 2 : 0)
    readonly property var lines: live ? Curve.segments(buckets, chartWidth, plotHeight, scaleMaximum, pointPadding, Format.dateKey(new Date())) : []
    readonly property var points: lines.reduce((all, group) => all.concat(group), [])
    readonly property var highlighted: highlightedIndex < 0 ? null : points.find(point => point.index === highlightedIndex) ?? null
    readonly property color strokeColor: Theme.primary
    readonly property color fillColor: Theme.withAlpha(Theme.primary, Theme.stateLayerFocus)
    signal bucketActivated(var selection)
    title: I18n.trFor(pluginId, "Usage over time")
    implicitHeight: plotHeight + Theme.fontSizeSmall * 2 + Theme.buttonHeightXS + pad * 2 + Theme.fontSizeMedium + Theme.spacingL * 2
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    onLinesChanged: { highlightedIndex = -1; repaint(); }
    onStrokeColorChanged: repaint()
    onFillColorChanged: repaint()
    onLiveChanged: { if (!live) highlightedIndex = -1; else repaint(); }

    function repaint() { if (live && canvas) canvas.requestPaint(); }
    function focusPoint(direction) {
        if (!points.length) return;
        const current = points.findIndex(point => point.index === highlightedIndex);
        const next = current < 0 ? 0 : Math.max(0, Math.min(points.length - 1, current + direction));
        highlightedIndex = points[next].index;
        plot.contentX = Math.max(0, Math.min(chartWidth - plot.width, points[next].x - plot.width / 2));
    }

    Column {
        width: parent.width
        spacing: Theme.spacingS
        StyledText {
            width: parent.width
            height: Theme.buttonHeightXS
            verticalAlignment: Text.AlignVCenter
            text: root.highlighted ? Format.periodLabel({start: Format.bucketSelection(root.buckets[root.highlightedIndex]).anchor, end: Format.bucketSelection(root.buckets[root.highlightedIndex]).anchor}, root.buckets[root.highlightedIndex].date.length === 7 ? "month" : "day", Qt.locale()) + " · " + Format.compactDuration(root.buckets[root.highlightedIndex].seconds) : I18n.trFor(root.pluginId, "Explore the trend")
            color: root.mutedColor
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
        }
        Item {
            width: parent.width
            height: root.plotHeight + Theme.fontSizeSmall * 2 + Theme.spacingM
            Repeater {
                model: 3
                StyledText {
                    required property int index
                    y: root.pointPadding + index * (root.plotHeight - root.pointPadding * 2) / 2 - height / 2
                    width: Theme.fontSizeSmall * 4
                    text: Format.compactDuration(root.scaleMaximum * (1 - index / 2))
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.mutedColor
                }
            }
            DFlickable {
                id: plot
                anchors.left: parent.left
                anchors.leftMargin: Theme.fontSizeSmall * 4
                anchors.right: parent.right
                height: parent.height
                horizontal: true
                contentWidth: root.chartWidth
                contentHeight: height
                clip: true
                fadeEdges: root.scrollable
                showScrollBar: root.scrollable
                enabled: root.live
                Item {
                    width: root.chartWidth
                    height: plot.height
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            x: root.pointPadding
                            y: root.pointPadding + index * (root.plotHeight - root.pointPadding * 2) / 2
                            width: parent.width - root.pointPadding * 2
                            height: Theme.outlineWidth
                            color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus)
                        }
                    }
                    Canvas {
                        id: canvas
                        width: root.chartWidth
                        height: root.plotHeight
                        visible: root.live
                        antialiasing: true
                        onWidthChanged: root.repaint()
                        onHeightChanged: root.repaint()
                        onAvailableChanged: root.repaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            if (!root.live) return;
                            ctx.lineCap = "round";
                            ctx.lineJoin = "round";
                            ctx.lineWidth = Theme.outlineWidth + Theme.outlineWidthFocused;
                            ctx.strokeStyle = root.strokeColor;
                            for (const group of root.lines) {
                                const curves = Curve.cubics(group);
                                if (curves.length) {
                                    ctx.beginPath(); ctx.moveTo(group[0].x, group[0].y);
                                    for (const curve of curves)
                                        ctx.bezierCurveTo(curve.c1.x, curve.c1.y, curve.c2.x, curve.c2.y, curve.end.x, curve.end.y);
                                    ctx.stroke();
                                    ctx.lineTo(group[group.length - 1].x, height - root.pointPadding);
                                    ctx.lineTo(group[0].x, height - root.pointPadding);
                                    ctx.closePath();
                                    const gradient = ctx.createLinearGradient(0, 0, 0, height);
                                    gradient.addColorStop(0, root.fillColor);
                                    gradient.addColorStop(1, Theme.withAlpha(root.strokeColor, 0));
                                    ctx.fillStyle = gradient; ctx.fill();
                                } else {
                                    ctx.beginPath(); ctx.arc(group[0].x, group[0].y, Theme.spacingXS, 0, Math.PI * 2);
                                    ctx.fillStyle = root.strokeColor; ctx.fill();
                                }
                            }
                        }
                    }
                    Rectangle {
                        visible: !!root.highlighted
                        x: (root.highlighted?.x ?? 0) - width / 2
                        y: root.pointPadding
                        width: Theme.outlineWidth
                        height: root.plotHeight - root.pointPadding * 2
                        color: Theme.withAlpha(Theme.primary, 0.4)
                    }
                    Rectangle {
                        visible: !!root.highlighted
                        x: (root.highlighted?.x ?? 0) - width / 2
                        y: (root.highlighted?.y ?? 0) - height / 2
                        width: Theme.spacingS
                        height: width
                        radius: width / 2
                        color: Theme.primary
                        border.width: Theme.outlineWidthFocused
                        border.color: Theme.surfaceText
                    }
                    MouseArea {
                        anchors.fill: parent
                        height: root.plotHeight
                        hoverEnabled: true
                        onPositionChanged: mouse => {
                            let nearest = null;
                            for (const point of root.points)
                                if (!nearest || Math.abs(point.x - mouse.x) < Math.abs(nearest.x - mouse.x)) nearest = point;
                            root.highlightedIndex = nearest?.index ?? -1;
                        }
                        onClicked: {
                            focusTarget.forceActiveFocus();
                            if (root.highlighted) root.bucketActivated(Format.bucketSelection(root.buckets[root.highlightedIndex]));
                        }
                    }
                    Repeater {
                        model: root.live ? root.buckets : []
                        StyledText {
                            required property var modelData
                            required property int index
                            y: root.plotHeight + Theme.spacingS
                            x: Math.max(0, Math.min(root.chartWidth - implicitWidth, root.pointPadding + (root.buckets.length === 1 ? 0.5 : index / (root.buckets.length - 1)) * (root.chartWidth - root.pointPadding * 2) - implicitWidth / 2))
                            visible: index % Math.max(1, Math.ceil(root.buckets.length / 7)) === 0 || index === root.buckets.length - 1
                            text: modelData.date.length === 7 ? Format.parseDate(modelData.date + "-01").toLocaleDateString(Qt.locale(), "MMM") : String(Number(modelData.date.slice(-2)))
                            font.pixelSize: Theme.fontSizeSmall
                            color: root.mutedColor
                        }
                    }
                }
            }
            FocusScope {
                id: focusTarget
                anchors.fill: plot
                activeFocusOnTab: root.live && root.points.length > 0
                Accessible.name: I18n.trFor(root.pluginId, "Usage trend. Use arrow keys to explore and Enter to open a point.")
                onActiveFocusChanged: if (activeFocus) root.focusPoint(0)
                Keys.onLeftPressed: root.focusPoint(-1)
                Keys.onRightPressed: root.focusPoint(1)
                Keys.onReturnPressed: if (root.highlighted) root.bucketActivated(Format.bucketSelection(root.buckets[root.highlightedIndex]))
                Keys.onEnterPressed: if (root.highlighted) root.bucketActivated(Format.bucketSelection(root.buckets[root.highlightedIndex]))
                Rectangle { anchors.fill: parent; color: "transparent"; radius: Theme.cornerRadius; border.width: focusTarget.activeFocus ? Theme.outlineWidthFocused : 0; border.color: Theme.primary }
            }
        }
    }
}
