// When in the week something happens: one row per weekday, one cell per hour, darker to brighter by the average
// of that hour. The right column gives each weekday's average as a figure. Not recorded hours stay empty.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Mirror.js" as Mirror

Item {
    id: root
    objectName: "digitalActivityRhythm"
    property string pluginId: "wellbeingInsights"
    // {grid: [weekday (Sunday first)][hour], days: [calendar days behind each weekday]}
    property var rhythm: null
    property int firstDay: 1
    property var formatValue: value => String(value)
    readonly property var order: Array.from({length: 7}, (_, index) => (firstDay + index) % 7)
    readonly property real labelWidth: Theme.fontSizeMedium * 2.8
    readonly property real totalWidth: Theme.fontSizeMedium * 6
    readonly property real cell: Math.max(4, (width - labelWidth - totalWidth) / 24)
    readonly property real rowHeight: Math.max(14, Math.min(22, cell * 0.72))
    function average(weekday, hour) {
        const total = rhythm?.grid?.[weekday]?.[hour], days = rhythm?.days?.[weekday] ?? 0;
        return total === null || total === undefined || days === 0 ? null : total / days;
    }
    readonly property real peak: {
        let highest = 0;
        for (let weekday = 0; weekday < 7; weekday++) for (let hour = 0; hour < 24; hour++) highest = Math.max(highest, average(weekday, hour) ?? 0);
        return highest;
    }
    readonly property int markedHour: pointer.containsMouse ? Math.max(0, Math.min(23, Math.floor(pointer.mouseX / cell))) : -1
    readonly property int markedRow: pointer.containsMouse ? Math.max(0, Math.min(6, Math.floor(pointer.mouseY / rowHeight))) : -1
    implicitHeight: rowHeight * 7 + Theme.spacingXS + Theme.fontSizeSmall + 2
    Accessible.role: Accessible.Chart
    Accessible.name: I18n.trFor(pluginId, "Average by weekday and hour")
    function dayName(weekday, format) { return Qt.locale().dayName(weekday, format); }

    Repeater {
        model: 7
        Item {
            id: line
            required property int index
            readonly property int weekday: root.order[index]
            readonly property var dayAverage: {
                const hours = root.rhythm?.grid?.[weekday] ?? [], days = root.rhythm?.days?.[weekday] ?? 0;
                const known = hours.filter(value => value !== null);
                return known.length && days > 0 ? known.reduce((sum, value) => sum + value, 0) / days : null;
            }
            y: index * root.rowHeight
            width: root.width
            height: root.rowHeight
            Caption { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: root.dayName(line.weekday, Locale.ShortFormat); color: Theme.withAlpha(Theme.surfaceText, root.markedRow === line.index ? 1 : Ink.secondary) }
            Repeater {
                model: 24
                Rectangle {
                    required property int index
                    readonly property var amount: root.average(line.weekday, index)
                    readonly property bool marked: root.markedRow === line.index && root.markedHour === index
                    x: Mirror.place(I18n.isRtl, root.width, root.labelWidth + index * root.cell + 1, width)
                    y: 1
                    width: root.cell - 2
                    height: root.rowHeight - 2
                    radius: 3
                    // A gentle curve keeps quiet hours distinguishable from empty ones.
                    color: Theme.withAlpha(Theme.surfaceText, amount === null ? 0.025 : amount === 0 ? 0.05 : 0.1 + 0.85 * Math.pow(amount / root.peak, 0.75))
                    border.width: marked ? 2 : 0
                    border.color: Theme.primary
                    Behavior on color { enabled: !DCommon.Style.reduceMotion; ColorAnimation { duration: Theme.mediumDuration } }
                }
            }
            StyledText {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: line.dayAverage === null ? "—" : root.formatValue(line.dayAverage)
                color: Theme.withAlpha(Theme.surfaceText, line.dayAverage === null ? Ink.tertiary : 1)
                font.pixelSize: Theme.fontSizeSmall + 1
                font.features: ({tnum: 1})
                wrapMode: Text.NoWrap
            }
        }
    }
    Repeater {
        model: [0, 6, 12, 18]
        Caption { required property int modelData; x: Mirror.place(I18n.isRtl, root.width, root.labelWidth + modelData * root.cell + 1, width); y: root.rowHeight * 7 + Theme.spacingXS; text: String(modelData).padStart(2, "0") }
    }
    Caption {
        anchors.right: parent.right
        y: root.rowHeight * 7 + Theme.spacingXS
        text: I18n.trFor(root.pluginId, "Average day")
    }
    Caption {
        visible: root.markedHour >= 0
        x: Mirror.place(I18n.isRtl, root.width, root.labelWidth + root.cell * 24 - width, width)
        y: root.rowHeight * 7 + Theme.spacingXS
        color: Theme.surfaceText
        font.features: ({tnum: 1})
        text: {
            if (root.markedHour < 0) return "";
            const weekday = root.order[root.markedRow], amount = root.average(weekday, root.markedHour);
            return root.dayName(weekday, Locale.LongFormat) + " " + String(root.markedHour).padStart(2, "0") + ":00  " + (amount === null ? I18n.trFor(root.pluginId, "Not recorded") : root.formatValue(amount));
        }
    }
    MouseArea {
        id: pointer
        x: Mirror.place(I18n.isRtl, root.width, root.labelWidth, width)
        width: root.cell * 24
        height: root.rowHeight * 7
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
