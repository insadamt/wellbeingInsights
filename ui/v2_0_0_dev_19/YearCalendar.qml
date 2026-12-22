// A year of days, one column per week. Brighter is more; a click opens the day.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Calendar.js" as Calendar
import "Ink.js" as Ink
import "Mirror.js" as Mirror
import "Presentation.js" as Dates

Item {
    id: root
    objectName: "digitalActivityYearCalendar"
    property string pluginId: "wellbeingInsights"
    property int year: new Date().getFullYear()
    property var values: []
    property int firstDay: 1
    property string today: ""
    property var formatValue: value => String(value)
    readonly property string start: String(year).padStart(4, "0") + "-01-01"
    readonly property int lead: (Dates.parseDate(start).getDay() - firstDay + 7) % 7
    readonly property int weeks: Math.ceil((lead + values.length) / 7)
    readonly property real labelWidth: Theme.fontSizeMedium * 2.8
    readonly property real cell: Math.max(5, Math.min(17, (width - labelWidth) / Math.max(1, weeks)))
    readonly property real peak: Math.max(1e-9, ...values.map(value => value ?? 0))
    readonly property int marked: {
        if (!pointer.containsMouse) return -1;
        const index = Math.floor(pointer.mouseX / cell) * 7 + Math.floor(pointer.mouseY / cell) - lead;
        return index >= 0 && index < values.length ? index : -1;
    }
    readonly property string markedKey: marked >= 0 ? Calendar.shiftDay(start, marked) : ""
    signal opened(string key)
    implicitHeight: cell * 7 + Theme.spacingXS + Theme.fontSizeSmall + 2
    Accessible.role: Accessible.Chart
    Accessible.name: I18n.trFor(pluginId, "Every day of %1").arg(year)

    Repeater {
        model: [0, 2, 4]
        Caption {
            required property int modelData
            anchors.left: parent?.left
            y: modelData * root.cell + (root.cell - height) / 2
            text: Qt.locale().dayName((root.firstDay + modelData) % 7, Locale.ShortFormat)
        }
    }
    Item {
        id: field
        x: Mirror.place(I18n.isRtl, root.width, root.labelWidth, width)
        width: root.cell * root.weeks
        height: root.cell * 7
        Repeater {
            model: root.values.length
            Rectangle {
                required property int index
                readonly property var amount: root.values[index]
                readonly property int slot: index + root.lead
                x: Mirror.place(I18n.isRtl, field.width, Math.floor(slot / 7) * root.cell + 1, width)
                y: slot % 7 * root.cell + 1
                width: root.cell - 2
                height: root.cell - 2
                radius: Math.min(3, width / 4)
                color: Theme.withAlpha(Theme.surfaceText, amount === null || amount === undefined ? 0.035 : amount === 0 ? 0.07 : 0.14 + 0.8 * Math.pow(amount / root.peak, 0.8))
                border.width: index === root.marked ? 2 : 0
                border.color: Theme.primary
            }
        }
        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            readonly property bool open: root.marked >= 0 && root.markedKey <= root.today
            cursorShape: open ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (open) root.opened(root.markedKey)
        }
    }
    Repeater {
        model: 12
        Caption {
            required property int index
            readonly property int offset: Math.round((new Date(root.year, index, 1, 12) - new Date(root.year, 0, 1, 12)) / 86400000)
            visible: root.markedKey === ""
            x: Mirror.place(I18n.isRtl, root.width, root.labelWidth + Math.ceil((offset + root.lead) / 7) * root.cell + 1, width)
            y: root.cell * 7 + Theme.spacingXS
            text: new Date(root.year, index, 1).toLocaleDateString(Qt.locale(), "MMM")
        }
    }
    Caption {
        visible: root.markedKey !== ""
        x: Mirror.place(I18n.isRtl, root.width, root.labelWidth + 1, width)
        y: root.cell * 7 + Theme.spacingXS
        color: Theme.surfaceText
        text: root.markedKey === "" ? "" : Dates.periodLabel({start: root.markedKey, end: root.markedKey}, "day", Qt.locale()) + "  "
            + (root.values[root.marked] === null || root.values[root.marked] === undefined ? I18n.trFor(root.pluginId, "Not recorded") : root.formatValue(root.values[root.marked]))
    }
}
