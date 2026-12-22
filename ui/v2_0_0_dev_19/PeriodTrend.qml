// The last seven periods as a way to move between them: hover reads one, a click opens it.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Comparison.js" as Comparison
import "Ink.js" as Ink

Item {
    id: root
    objectName: "digitalActivityTrend"
    property string pluginId: "wellbeingInsights"
    // {start, end, value, observed}, oldest first; the last one is the shown period.
    property var entries: []
    property string period: "day"
    property bool inProgress: false
    property var formatValue: value => String(value)
    property real plotHeight: Theme.fontSizeMedium * 8
    readonly property int marked: pointer.containsMouse ? bars.indexAt(pointer.mouseX) : -1
    readonly property var markedEntry: entries[marked] ?? null
    readonly property bool useful: entries.filter(entry => entry.observed !== false).length > 1
    readonly property var labels: entries.map(entry => Comparison.barLabel(entry, period, Qt.locale()))
    // Name every bar while the names fit, otherwise every second or third one counted back from the shown period.
    readonly property int stride: Math.max(1, Math.ceil((longest.advanceWidth + Theme.spacingXS) / Math.max(1, bars.slot)))
    signal opened(var selection)
    implicitWidth: Theme.fontSizeMedium * 14
    implicitHeight: caption.implicitHeight + Theme.spacingS + plotHeight + Theme.spacingS + Theme.fontSizeSmall + 2
    Accessible.role: Accessible.Chart
    Accessible.name: caption.text + ": " + entries.map(entry => Comparison.barTitle(entry, period, Qt.locale()) + " " + formatValue(entry.value)).join(", ")

    TextMetrics { id: longest; font: caption.font; text: root.labels.reduce((widest, label) => label.length > widest.length ? label : widest, "") }
    Caption {
        id: caption
        width: parent.width
        text: root.markedEntry ? Comparison.barTitle(root.markedEntry, root.period, Qt.locale()) + "  " + (root.markedEntry.observed === false ? I18n.trFor(root.pluginId, "Not recorded") : root.formatValue(root.markedEntry.value))
            : Comparison.trendCaption(text => I18n.trFor(root.pluginId, text), root.period)
        color: Theme.withAlpha(Theme.surfaceText, root.markedEntry ? 1 : Ink.secondary)
        font.features: ({tnum: 1})
    }
    Bars {
        id: bars
        anchors.top: caption.bottom
        anchors.topMargin: Theme.spacingS
        width: parent.width
        height: root.plotHeight
        values: root.entries.map(entry => entry.observed === false ? null : entry.value)
        current: root.inProgress ? root.entries.length - 1 : -1
        highlighted: root.marked
        selected: root.entries.length - 1
        widestBar: 22
    }
    Rectangle { anchors.top: bars.bottom; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.strongLine) }
    Repeater {
        model: root.entries.length
        Caption {
            required property int index
            readonly property bool shown: index === root.entries.length - 1 || index === root.marked
            visible: (root.entries.length - 1 - index) % root.stride === 0
            text: root.labels[index] ?? ""
            color: Theme.withAlpha(Theme.surfaceText, shown ? 1 : Ink.secondary)
            x: bars.centerOf(index) - width / 2
            y: bars.y + bars.height + Theme.spacingS
        }
    }
    MouseArea {
        id: pointer
        anchors.fill: bars
        hoverEnabled: true
        cursorShape: root.marked >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.markedEntry) root.opened({kind: root.period, anchor: root.markedEntry.start})
    }
}
