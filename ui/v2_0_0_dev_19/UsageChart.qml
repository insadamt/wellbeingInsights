// Event-driven rounded line chart with floating callout tooltip and real calendar gaps.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import qs.DCommon.Common as DCommon
import "Presentation.js" as Format
import "Curve.js" as Curve

DCard {
    id: root
    objectName: "wellbeingUsageChart"
    property string pluginId: "wellbeingInsights"
    property string metric: "screen_time"
    property var measurementFormatter: null
    property bool drillDown: true
    property string inlineTitle: ""
    property Component headerControl: null
    property string footerLabel: ""
    property string footerValue: ""
    property real minimumPlotHeight: 0
    property var buckets: []
    property string period: "week"
    property bool live: false
    property int highlightedIndex: -1
    property var scrollHost: null
    property var targetPoint: null
    property bool animateMovement: false
    property real animatedX: targetPoint?.x ?? 0
    readonly property real scaleMaximum: {
        const maximum = buckets.reduce((highest, bucket) => Math.max(highest, bucket.seconds), 0);
        const step = metric === "screen_time" ? 3600 : 2 * Math.pow(10, Math.max(0, Math.floor(Math.log10(Math.max(1, maximum))) - 1));
        return Math.max(step, Math.ceil(maximum / step) * step);
    }
    readonly property bool scrollable: (period === "custom" || period === "all") && buckets.length > 24
    readonly property string today: Format.dateKey(new Date())
    readonly property int recordedPoints: buckets.reduce((count, bucket) =>
        count + (bucket.observed_days && (bucket.day ?? (bucket.date.length === 7 ? bucket.date + "-01" : bucket.date)) <= today ? 1 : 0), 0)
    readonly property real plotHeight: Math.max(minimumPlotHeight, Theme.fontSizeMedium * (recordedPoints < 2 ? 5.5 : width < Theme.fontSizeMedium * 42 ? 7.5 : 9))
    readonly property real yAxisWidth: Math.max(58, Theme.fontSizeSmall * 4.8)
    readonly property real pointPadding: Theme.spacingM
    readonly property real chartWidth: Math.max(plot?.width ?? 0, scrollable ? buckets.length * Theme.spacingXL * 2 : 0)
    readonly property var lines: live ? Curve.segments(buckets, chartWidth, plotHeight, scaleMaximum, pointPadding, today) : []
    readonly property var points: lines.reduce((all, group) => { for (const point of group) all.push(point); return all; }, [])
    readonly property var curves: lines.map(group => Curve.cubics(group))
    readonly property var highlighted: targetPoint ? Curve.inspect(lines, animatedX, curves) : null
    readonly property int inspectedIndex: highlighted?.index ?? -1
    readonly property var inspectedBucket: buckets[inspectedIndex] ?? null
    readonly property real renderScale: 2
    readonly property var visibleTicks: axisTicks()
    property color strokeColor: Theme.primary
    readonly property color fillColor: Theme.withAlpha(strokeColor, 0.14)
    signal bucketActivated(var selection)
    title: I18n.trFor(pluginId, metric === "screen_time" ? "Usage over time" : Format.metricLabel(metric))
    color: Theme.surfaceContainerHigh
    Accessible.name: inlineTitle || title
    implicitHeight: chartContent.implicitHeight + pad * 2 + (inlineTitle ? 0 : Theme.fontSizeMedium + Theme.spacingM)
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    onLinesChanged: { highlightedIndex = -1; targetPoint = null; animateMovement = false; repaint(); }
    onStrokeColorChanged: repaint()
    onFillColorChanged: repaint()
    onLiveChanged: { if (!live) { highlightedIndex = -1; targetPoint = null; animateMovement = false; } else repaint(); }

    // Reveal the cached surface once per time range, without repainting on each frame.
    readonly property string rangeKey: live && recordedPoints > 0
        ? [period, metric, buckets[0].date, buckets[buckets.length - 1].date].join("/") : ""
    property real revealProgress: 1
    readonly property bool canReveal: rangeKey !== "" && !DCommon.Style.reduceMotion
    function finishReveal() {
        reveal.stop();
        revealProgress = 1;
    }
    onRangeKeyChanged: {
        finishReveal();
        if (canReveal) reveal.restart();
    }
    onCanRevealChanged: if (!canReveal) finishReveal()
    NumberAnimation {
        id: reveal
        target: root
        property: "revealProgress"
        from: 0
        to: 1
        duration: Theme.mediumDuration + Theme.shortDuration
        easing.type: Easing.OutCubic
    }

    Behavior on animatedX {
        enabled: root.animateMovement && root.live && !DCommon.Style.reduceMotion
        NumberAnimation { duration: Theme.shortDuration + Theme.shorterDuration; easing.type: Easing.OutCubic }
    }

    function axisTicks() {
        if (!live || !buckets.length || !plot || plot.width <= pointPadding * 2) return [];
        if (buckets.length === 1) return [{bucket: buckets[0], index: 0}];
        const slot = (chartWidth - pointPadding * 2) / (buckets.length - 1);
        const first = Math.max(0, Math.floor((plot.contentX - pointPadding) / slot));
        const last = Math.min(buckets.length - 1, Math.ceil((plot.contentX + plot.width - pointPadding) / slot));
        const capacity = Math.max(2, Math.min(7, Math.floor(plot.width / (Theme.fontSizeSmall * 4.4))));
        const stride = Math.max(1, Math.ceil((last - first + 1) / capacity));
        const ticks = [];
        for (let index = first; index <= last; index += stride) ticks.push({bucket: buckets[index], index: index});
        return ticks;
    }

    function measurement(value) { return measurementFormatter ? measurementFormatter(value) : Format.measurement(value, metric); }
    function repaint() { if (live && canvas) canvas.requestPaint(); }
    function inspectAt(x) {
        finishReveal();
        const point = Curve.inspect(lines, x, curves);
        animateMovement = !!targetPoint && !!point && targetPoint.group === point.group;
        targetPoint = point;
        highlightedIndex = point?.index ?? -1;
    }
    function routeWheel(event) {
        const direction = Curve.wheelDirection(event.angleDelta.x, event.angleDelta.y, event.pixelDelta.x, event.pixelDelta.y, !!(event.modifiers & Qt.ShiftModifier));
        const host = direction === "horizontal" ? (scrollable ? plot : null) : scrollHost;
        if (!host) { event.accepted = false; return; }
        if (event.phase === Qt.ScrollEnd) host.forwardWheelEnd();
        else host.forwardWheel(event);
        event.accepted = true;
    }
    function focusPoint(direction) {
        if (!points.length) return;
        const current = points.findIndex(point => point.index === highlightedIndex);
        const next = current < 0 ? 0 : Math.max(0, Math.min(points.length - 1, current + direction));
        inspectAt(points[next].x);
        plot.contentX = Math.max(0, Math.min(chartWidth - plot.width, points[next].x - plot.width / 2));
    }

    Column {
        id: chartContent
        width: parent.width
        spacing: root.inlineTitle ? Theme.spacingM : Theme.spacingXS
        RowLayout {
            width: parent.width
            visible: root.inlineTitle !== ""
            spacing: Theme.spacingS
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.inlineTitle
                color: Theme.surfaceText
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            Loader {
                active: root.headerControl !== null
                visible: active
                sourceComponent: root.headerControl
                Layout.preferredWidth: item?.width ?? 0
            }
        }
        StyledText {
            width: parent.width
            visible: root.recordedPoints === 0
            text: I18n.trFor(root.pluginId, "No tracking data for this period")
            color: root.mutedColor
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
        }
        Item {
            width: parent.width
            height: root.plotHeight + Theme.fontSizeSmall * 2 + Theme.spacingS
            Repeater {
                model: 3
                StyledText {
                    required property int index
                    y: root.pointPadding + index * (root.plotHeight - root.pointPadding * 2) / 2 - height / 2
                    width: root.yAxisWidth - Theme.spacingS
                    horizontalAlignment: Text.AlignRight
                    text: root.measurement(root.scaleMaximum * (1 - index / 2))
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.mutedColor
                    elide: Text.ElideRight
                }
            }
            DFlickable {
                id: plot
                onContentXChanged: root.repaint()
                anchors.left: parent.left
                anchors.leftMargin: root.yAxisWidth
                anchors.right: parent.right
                height: parent.height
                horizontal: true
                contentWidth: root.chartWidth
                contentHeight: height
                clip: true
                fadeEdges: root.scrollable
                showScrollBar: root.scrollable
                enabled: root.live
                wheelEnabled: root.scrollable
                Item {
                    width: root.chartWidth
                    height: plot.height
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            x: root.pointPadding
                            y: root.pointPadding + index * (root.plotHeight - root.pointPadding * 2) / 2
                            width: Math.max(0, parent.width - root.pointPadding * 2)
                            height: Theme.outlineWidth
                            color: Theme.withAlpha(Theme.outline, index === 2 ? 0.3 : 0.16)
                        }
                    }
                    Item {
                        id: revealMask
                        x: plot.contentX
                        width: plot.width * root.revealProgress
                        height: root.plotHeight
                        clip: root.revealProgress < 1
                    }
                    Canvas {
                        id: canvas
                        parent: revealMask
                        objectName: "wellbeingChartSurface"
                        width: Math.max(1, plot.width) * root.renderScale
                        height: root.plotHeight * root.renderScale
                        scale: 1 / root.renderScale
                        transformOrigin: Item.TopLeft
                        visible: root.live
                        antialiasing: true
                        onWidthChanged: root.repaint()
                        onHeightChanged: root.repaint()
                        onAvailableChanged: root.repaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            ctx.clearRect(0, 0, width, height);
                            if (!root.live) return;
                            ctx.scale(root.renderScale, root.renderScale);
                            ctx.translate(-plot.contentX, 0);
                            ctx.lineCap = "round";
                            ctx.lineJoin = "round";
                            ctx.lineWidth = Theme.outlineWidth + Theme.outlineWidthFocused;
                            ctx.strokeStyle = root.strokeColor;
                            for (let i = 0; i < root.lines.length; i++) {
                                const group = root.lines[i];
                                const curves = root.curves[i];
                                if (curves.length) {
                                    ctx.beginPath(); ctx.moveTo(group[0].x, group[0].y);
                                    for (const curve of curves)
                                        ctx.bezierCurveTo(curve.c1.x, curve.c1.y, curve.c2.x, curve.c2.y, curve.end.x, curve.end.y);
                                    ctx.stroke();
                                    ctx.lineTo(group[group.length - 1].x, root.plotHeight - root.pointPadding);
                                    ctx.lineTo(group[0].x, root.plotHeight - root.pointPadding);
                                    ctx.closePath();
                                    const gradient = ctx.createLinearGradient(0, 0, 0, root.plotHeight);
                                    gradient.addColorStop(0, root.fillColor);
                                    gradient.addColorStop(1, Theme.withAlpha(root.strokeColor, 0));
                                    ctx.fillStyle = gradient; ctx.fill();
                                    if (root.points.length <= 35) {
                                        ctx.fillStyle = root.strokeColor;
                                        for (const pt of group) {
                                            ctx.beginPath();
                                            ctx.arc(pt.x, pt.y, 2.5, 0, Math.PI * 2);
                                            ctx.fill();
                                        }
                                    }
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
                        color: Theme.withAlpha(root.strokeColor, 0.45)
                    }
                    Rectangle {
                        visible: !!root.highlighted
                        x: (root.highlighted?.x ?? 0) - width / 2
                        y: (root.highlighted?.y ?? 0) - height / 2
                        width: Theme.spacingS + 4
                        height: width
                        radius: width / 2
                        color: root.strokeColor
                        border.width: Theme.outlineWidthFocused
                        border.color: Theme.surfaceContainerHigh
                    }
                    Rectangle {
                        id: callout
                        visible: !!root.highlighted && !!root.inspectedBucket
                        readonly property real rawX: (root.highlighted?.x ?? 0) - width / 2
                        x: Math.max(plot.contentX + 4, Math.min(plot.contentX + plot.width - width - 4, rawX))
                        y: Math.max(4, Math.min(root.plotHeight - height - 4, (root.highlighted?.y ?? 0) - height - 10))
                        width: calloutText.implicitWidth + Theme.spacingM * 2
                        height: calloutText.implicitHeight + Theme.spacingXS * 2
                        radius: Theme.cornerRadius
                        color: Theme.surfaceContainerHigh
                        border.width: Theme.outlineWidth
                        border.color: Theme.withAlpha(root.strokeColor, 0.5)
                        StyledText {
                            id: calloutText
                            anchors.centerIn: parent
                            text: root.inspectedBucket
                                ? (root.inspectedBucket.label || Format.periodLabel({start: Format.bucketSelection(root.inspectedBucket).anchor, end: Format.bucketSelection(root.inspectedBucket).anchor}, root.inspectedBucket.date.length === 7 ? "month" : "day", Qt.locale()))
                                  + " · " + root.measurement(root.inspectedBucket.seconds)
                                : ""
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Theme.fontWeightMedium
                            color: Theme.surfaceText
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        height: root.plotHeight
                        hoverEnabled: true
                        cursorShape: root.drillDown && root.points.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onPositionChanged: mouse => root.inspectAt(mouse.x)
                        onExited: if (!focusTarget.activeFocus) { root.highlightedIndex = -1; root.targetPoint = null; }
                        onWheel: wheel => root.routeWheel(wheel)
                        onClicked: mouse => {
                            root.inspectAt(mouse.x);
                            if (root.highlightedIndex < 0) return;
                            focusTarget.forceActiveFocus();
                            if (root.drillDown) root.bucketActivated(Format.bucketSelection(root.buckets[root.highlightedIndex]));
                        }
                    }
                    Repeater {
                        model: root.visibleTicks
                        StyledText {
                            required property var modelData
                            readonly property int bucketIndex: modelData.index
                            readonly property var bucket: modelData.bucket
                            y: root.plotHeight + Theme.spacingS
                            x: Math.max(0, Math.min(root.chartWidth - implicitWidth, root.pointPadding + (root.buckets.length === 1 ? 0.5 : bucketIndex / (root.buckets.length - 1)) * (root.chartWidth - root.pointPadding * 2) - implicitWidth / 2))
                            text: bucket.label || (bucket.date.length === 7 ? Format.parseDate(bucket.date + "-01").toLocaleDateString(Qt.locale(), "MMM") : String(Number(bucket.date.slice(-2))))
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
                Accessible.name: I18n.trFor(root.pluginId, "Usage trend")
                Accessible.description: I18n.trFor(root.pluginId, root.drillDown ? "Use arrow keys to explore and Enter to open a point." : "Use arrow keys to explore the chart.")
                onActiveFocusChanged: if (activeFocus) root.focusPoint(0)
                Keys.onLeftPressed: root.focusPoint(-1)
                Keys.onRightPressed: root.focusPoint(1)
                Keys.onReturnPressed: if (root.drillDown && root.highlighted) root.bucketActivated(Format.bucketSelection(root.buckets[root.highlightedIndex]))
                Keys.onEnterPressed: if (root.drillDown && root.highlighted) root.bucketActivated(Format.bucketSelection(root.buckets[root.highlightedIndex]))
                Rectangle { anchors.fill: parent; color: "transparent"; radius: Theme.cornerRadius; border.width: focusTarget.activeFocus ? Theme.outlineWidthFocused : 0; border.color: root.strokeColor }
            }
        }
        RowLayout {
            width: parent.width
            visible: root.footerLabel !== "" || root.footerValue !== ""
            StyledText { Layout.fillWidth: true; text: root.footerLabel; color: root.mutedColor; font.pixelSize: Theme.fontSizeSmall }
            StyledText { text: root.footerValue; color: Theme.surfaceText; font.pixelSize: Theme.fontSizeSmall }
        }
    }
}
