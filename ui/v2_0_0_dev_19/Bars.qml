// Bars on one baseline with the previous period behind them: an outline where there was more, a cut across the
// bar where there was less. Bars keep their identity between reports, so a new period reshapes them in place.
// Null means not recorded and draws nothing; a measured zero keeps a sliver. Depends on BarMotion.js.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import "BarMotion.js" as BarMotion
import "Ink.js" as Ink

Item {
    id: root
    property var values: []
    property var ghost: []
    // Shared maximum when an axis is drawn; zero scales the bars to their own highest value.
    property real maximum: 0
    // Bucket still in progress, and buckets marked by the pointer or the selection.
    property int current: -1
    property int highlighted: -1
    property int selected: -1
    property real widestBar: 26
    property real gap: 0.34
    property real rounding: 4
    property color ink: Theme.surfaceText
    property color ground: Theme.surface
    property bool animated: true
    // A chart that only lends its measures to others draws nothing.
    property bool drawn: true
    readonly property int count: values?.length ?? 0
    readonly property real slot: count > 0 ? width / count : 0
    readonly property real barWidth: Math.max(1, Math.min(widestBar, slot * (1 - gap)))
    readonly property real scaleTop: maximum > 0 ? maximum
        : Math.max(1e-9, ...(values ?? []).map(value => value ?? 0), ...(ghost ?? []).slice(0, count).map(value => value ?? 0))
    // The first bars rise from the baseline one after another; later changes move together.
    property bool arrived: false

    // Heights as shares of the plot, so resizing moves nothing: what is asked for, where the bars head, where they left.
    readonly property var goal: drawn ? {now: BarMotion.shares(values, count, scaleTop), past: BarMotion.shares(ghost, count, scaleTop)} : null
    property var target: ({now: [], past: []})
    property var origin: ({now: [], past: []})
    property real progress: 1
    property bool staggered: false
    onGoalChanged: head()
    function head() {
        if (!goal || BarMotion.same(goal.now, target.now) && BarMotion.same(goal.past, target.past)) return;
        const standing = side => goal[side].map((share, index) => BarMotion.at(origin[side], target[side], index, progress, staggered));
        const from = {now: standing("now"), past: standing("past")};
        clock.stop();
        const moves = animated && visible && !DCommon.Style.reduceMotion;
        staggered = !arrived;
        progress = moves ? 0 : 1;
        origin = from;
        target = goal;
        if (moves) clock.start();
    }
    NumberAnimation { id: clock; target: root; property: "progress"; from: 0; to: 1; duration: Theme.mediumDuration + (root.staggered ? 170 : 0) }

    function indexAt(x) {
        if (count === 0 || x < 0 || x >= width) return -1;
        const index = Math.min(count - 1, Math.floor(x / slot));
        return I18n.isRtl ? count - 1 - index : index;
    }
    function centerOf(index) { return ((I18n.isRtl ? count - 1 - index : index) + 0.5) * slot; }

    onCountChanged: if (count > 0 && !arrived) arrival.restart()
    Component.onCompleted: { head(); if (count > 0) arrival.restart(); }
    Timer { id: arrival; interval: 260; onTriggered: root.arrived = true }

    Repeater {
        model: root.drawn ? root.count : 0
        Item {
            id: column
            required property int index
            readonly property var value: root.values[index]
            readonly property bool known: value !== null && value !== undefined
            readonly property bool marked: root.highlighted === index || root.highlighted < 0 && root.selected === index
            readonly property bool dimmed: !marked && (root.highlighted >= 0 || root.selected >= 0)
            readonly property real level: Math.max(!known ? 0 : value > 0 ? 2 : 1, BarMotion.at(root.origin.now, root.target.now, index, root.progress, root.staggered) * height)
            readonly property real pastLevel: BarMotion.at(root.origin.past, root.target.past, index, root.progress, root.staggered) * height
            x: root.centerOf(index) - root.barWidth / 2
            width: root.barWidth
            height: root.height
            Rectangle {
                visible: column.pastLevel > column.level + 0.5
                anchors.bottom: parent.bottom
                width: parent.width
                height: column.pastLevel
                topLeftRadius: Math.min(width / 2, root.rounding)
                topRightRadius: topLeftRadius
                // A one-pixel outline disappears on hairline bars, so those carry a fill instead.
                color: Theme.withAlpha(root.ink, width < 5 ? 0.2 : 0.06)
                border.width: width < 5 ? 0 : Theme.outlineWidth
                border.color: Theme.withAlpha(root.ink, column.marked ? 0.6 : Ink.ghost)
            }
            Rectangle {
                id: bar
                visible: column.level > 0
                anchors.bottom: parent.bottom
                width: parent.width
                height: column.level
                topLeftRadius: Math.min(width / 2, height / 2, root.rounding)
                topRightRadius: topLeftRadius
                color: Theme.withAlpha(root.ink, column.marked ? 1 : column.dimmed ? 0.4 : root.current === column.index ? 0.62 : 0.88)
            }
            Rectangle {
                visible: width >= 5 && column.pastLevel > 3 && column.pastLevel < column.level - 3
                y: parent.height - column.pastLevel - 1
                width: parent.width
                height: 2
                color: root.ground
            }
        }
    }
}
