// A day's connections on the clock: one line per network, one block per session. Pointing at a block reads it.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Mirror.js" as Mirror
import "NetworkFormatDecimal.js" as Bytes
import "Presentation.js" as Dates

Item {
    id: root
    objectName: "networkSessionTimeline"
    property string day: ""
    // {name, start_ms, last_ms, rx, tx}
    property var sessions: []
    property var marked: null
    readonly property var origin: Dates.parseDate(day) ? new Date(day + "T00:00:00").getTime() : 0
    readonly property var names: Array.from(new Set(sessions.map(session => session.name)))
    readonly property real labelWidth: Math.min(width * 0.28, Theme.fontSizeMedium * 9)
    readonly property real lineHeight: Theme.fontSizeMedium * 2
    function position(ms) { return labelWidth + (width - labelWidth) * Math.max(0, Math.min(1, (ms - origin) / 86400000)); }
    function clock(ms) { return Qt.formatTime(new Date(ms), "HH:mm"); }
    implicitHeight: names.length * lineHeight + Theme.spacingS + Theme.fontSizeSmall + 2

    Repeater {
        model: [0, 6, 12, 18, 24]
        Item {
            required property int modelData
            x: Mirror.place(I18n.isRtl, root.width, root.labelWidth + (root.width - root.labelWidth) * modelData / 24, 0)
            Rectangle { width: Theme.outlineWidth; height: root.names.length * root.lineHeight; color: Theme.withAlpha(Theme.surfaceText, Ink.line) }
            Caption { x: Mirror.place(I18n.isRtl, 0, modelData === 24 ? -width : modelData === 0 ? 0 : -width / 2, width); y: root.names.length * root.lineHeight + Theme.spacingS; text: String(modelData).padStart(2, "0"); visible: root.marked === null || modelData === 0 }
        }
    }
    Repeater {
        model: root.names
        Caption {
            required property string modelData
            required property int index
            x: Mirror.place(I18n.isRtl, root.width, 0, width)
            y: index * root.lineHeight + (root.lineHeight - height) / 2
            width: root.labelWidth - Theme.spacingM
            horizontalAlignment: Text.AlignLeft
            text: modelData
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall + 1
            color: Theme.withAlpha(Theme.surfaceText, root.marked === null || root.marked.name === modelData ? 1 : Ink.secondary)
        }
    }
    Repeater {
        model: root.sessions
        Rectangle {
            id: block
            required property var modelData
            readonly property bool lit: root.marked === modelData
            readonly property real from: root.position(modelData.start_ms)
            x: Mirror.place(I18n.isRtl, root.width, from, width)
            y: root.names.indexOf(modelData.name) * root.lineHeight + root.lineHeight * 0.2
            width: Math.max(3, root.position(modelData.last_ms) - from)
            height: root.lineHeight * 0.6
            radius: Math.min(4, width / 2)
            color: Theme.withAlpha(Theme.surfaceText, lit ? 1 : root.marked ? 0.4 : 0.8)
            HoverHandler { onHoveredChanged: root.marked = hovered ? block.modelData : root.marked === block.modelData ? null : root.marked }
        }
    }
    Caption {
        visible: root.marked !== null
        anchors.right: parent.right
        y: root.names.length * root.lineHeight + Theme.spacingS
        color: Theme.surfaceText
        font.features: ({tnum: 1})
        text: root.marked ? root.clock(root.marked.start_ms) + " – " + root.clock(root.marked.last_ms) + "   " + Bytes.pair(text => I18n.trFor("wellbeingInsights", text), root.marked.rx, root.marked.tx) : ""
    }
}
