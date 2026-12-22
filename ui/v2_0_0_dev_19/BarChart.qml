// Main history chart: bars with the previous period behind them, a readable axis and one callout that follows the
// pointer or the arrow keys. Click or Enter opens the bucket when there is something finer to show.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Buckets.js" as Buckets
import "Ink.js" as Ink
import "Scale.js" as Scale

Item {
    id: root
    property string pluginId: "wellbeingInsights"
    // Bucket keys in order (see Buckets.js) with one value and one previous value each.
    property var keys: []
    property var values: []
    property var ghost: []
    property string ghostLabel: ""
    property bool time: false
    property real minimumPeak: 0
    property var formatValue: value => String(value)
    property var formatTick: formatValue
    property int current: -1
    property int selected: -1
    property bool opens: false
    property real plotHeight: Theme.fontSizeMedium * 11
    property var scrollHost: null
    property int focused: -1
    readonly property int highlighted: pointer.containsMouse && pointer.index >= 0 ? pointer.index : activeFocus ? focused : -1
    readonly property bool recorded: values.some(value => value !== null && value !== undefined)
    readonly property real peak: Math.max(0, ...values.map(value => value ?? 0), ...(ghost ?? []).slice(0, values.length).map(value => value ?? 0))
    readonly property var scale: Scale.axis(peak, time, minimumPeak)
    readonly property real gutter: Math.ceil(Math.max(...scale.ticks.map(tick => metrics.advanceWidth(formatTick(tick))))) + Theme.spacingS + 2
    signal activated(int index)
    implicitHeight: plotHeight + Theme.fontSizeSmall + Theme.spacingM + Theme.spacingXS
    activeFocusOnTab: recorded
    Accessible.role: Accessible.Chart
    Accessible.name: highlighted >= 0 ? Buckets.title(keys[highlighted], Qt.locale()) + ", " + describe(highlighted) : I18n.trFor(pluginId, "History chart")

    function describe(index) {
        const value = values[index];
        if (value !== null && value !== undefined) return formatValue(value);
        return I18n.trFor(pluginId, current >= 0 && index > current ? "Not yet" : "Not recorded");
    }
    function step(direction) {
        if (!recorded) return;
        const start = focused < 0 ? (current >= 0 ? current : values.length) - (direction > 0 ? 1 : 0) : focused;
        focused = Math.max(0, Math.min(values.length - 1, start + direction));
    }
    function open(index) { if (opens && index >= 0 && Buckets.target(keys[index]) !== null) activated(index); }
    onKeysChanged: focused = -1
    onActiveFocusChanged: if (!activeFocus) focused = -1
    Keys.onLeftPressed: step(I18n.isRtl ? 1 : -1)
    Keys.onRightPressed: step(I18n.isRtl ? -1 : 1)
    Keys.onReturnPressed: open(focused)
    Keys.onEnterPressed: open(focused)

    FontMetrics { id: metrics; font.pixelSize: Theme.fontSizeSmall; font.family: probe.font.family }
    Caption { id: probe; visible: false }

    Repeater {
        model: root.scale.ticks
        Item {
            id: tick
            required property real modelData
            y: root.plotHeight * (1 - modelData / root.scale.top)
            width: root.width
            Caption {
                anchors.right: plot.left
                anchors.rightMargin: Theme.spacingS
                y: -height / 2
                text: root.formatTick(tick.modelData)
                font.features: ({tnum: 1})
            }
            Rectangle {
                anchors.left: plot.left
                anchors.right: plot.right
                height: Theme.outlineWidth
                color: Theme.withAlpha(Theme.surfaceText, tick.modelData === 0 ? Ink.strongLine : Ink.line)
            }
            Item { id: plot; anchors.left: parent.left; anchors.leftMargin: root.gutter; anchors.right: parent.right }
        }
    }

    Item {
        id: area
        anchors.left: parent.left
        anchors.leftMargin: root.gutter
        anchors.right: parent.right
        height: root.plotHeight

        Rectangle {
            visible: root.highlighted >= 0
            x: bars.centerOf(root.highlighted) - width / 2
            width: Math.max(bars.slot, 3)
            height: parent.height
            radius: Math.min(width / 2, Theme.cornerRadius / 3)
            color: Theme.withAlpha(Theme.surfaceText, Ink.fill)
        }
        Bars {
            id: bars
            anchors.fill: parent
            values: root.values
            ghost: root.ghost
            maximum: root.scale.top
            current: root.current
            highlighted: root.highlighted
            selected: root.selected
        }
        Caption {
            anchors.centerIn: parent
            visible: !root.recorded
            text: I18n.trFor(root.pluginId, "Nothing recorded in this period")
        }
        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            readonly property int index: containsMouse ? bars.indexAt(mouseX) : -1
            cursorShape: root.opens && index >= 0 && Buckets.target(root.keys[index]) !== null ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.open(index)
            onWheel: wheel => {
                if (!root.scrollHost) { wheel.accepted = false; return; }
                if (wheel.phase === Qt.ScrollEnd) root.scrollHost.forwardWheelEnd();
                else root.scrollHost.forwardWheel(wheel);
            }
        }
        Rectangle {
            id: callout
            readonly property real center: root.highlighted >= 0 ? bars.centerOf(root.highlighted) : lastCenter
            property real lastCenter: 0
            readonly property var past: root.ghost?.[root.highlighted]
            readonly property bool compares: root.ghostLabel !== "" && past !== null && past !== undefined
            onCenterChanged: if (root.highlighted >= 0) lastCenter = center
            z: 2
            opacity: root.highlighted >= 0 ? 1 : 0
            visible: opacity > 0
            // Beside the bar, not on it: the marked value stays visible.
            x: {
                const after = center + bars.slot / 2 + Theme.spacingS, before = center - bars.slot / 2 - Theme.spacingS - width;
                if (I18n.isRtl) return before >= 0 ? before : Math.min(area.width - width, after);
                return after + width <= area.width ? after : Math.max(0, before);
            }
            y: 0
            width: calloutBody.implicitWidth + Theme.spacingM * 2
            height: calloutBody.implicitHeight + Theme.spacingS * 2
            radius: Theme.cornerRadius / 2
            color: Theme.surfaceContainerHigh
            border.width: Theme.outlineWidth
            border.color: Theme.withAlpha(Theme.surfaceText, Ink.strongLine)
            Behavior on opacity { enabled: !DCommon.Style.reduceMotion; NumberAnimation { duration: Theme.shorterDuration } }
            Behavior on x { enabled: callout.opacity === 1; Settle { quick: true } }
            Column {
                id: calloutBody
                x: Theme.spacingM
                y: Theme.spacingS
                spacing: 1
                Caption { text: root.highlighted >= 0 ? Buckets.title(root.keys[root.highlighted], Qt.locale()) : "" }
                StyledText {
                    text: root.highlighted >= 0 ? root.describe(root.highlighted) : ""
                    font.weight: Theme.fontWeightMedium
                    font.features: ({tnum: 1})
                    wrapMode: Text.NoWrap
                }
                Caption {
                    visible: callout.compares
                    text: callout.compares ? root.ghostLabel + "  " + root.formatValue(callout.past) : ""
                    font.features: ({tnum: 1})
                }
            }
        }
        FocusRing { visible: root.activeFocus && !pointer.containsMouse; radius: Theme.cornerRadius / 2 }
    }

    Repeater {
        model: Buckets.ticks(root.keys, Math.floor(area.width / (Theme.fontSizeSmall * (root.keys.length === 7 ? 3.4 : root.keys.length > 31 ? 4.4 : 2.6))))
        Caption {
            required property int modelData
            readonly property bool now: modelData === root.current
            text: Buckets.axisLabel(root.keys[modelData] ?? "", root.keys.length, Qt.locale())
            color: Theme.withAlpha(Theme.surfaceText, now || modelData === root.highlighted ? 1 : Ink.secondary)
            x: Math.max(area.x - (I18n.isRtl ? 0 : Theme.spacingXS), Math.min((I18n.isRtl ? area.x + area.width + Theme.spacingXS : root.width) - width, area.x + bars.centerOf(modelData) - width / 2))
            y: root.plotHeight + Theme.spacingS
        }
    }
}
