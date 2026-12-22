// The two long views a report page ends with: every day of a year, and the hours of an average week.
import QtQuick
import qs.Common
import "Ink.js" as Ink

Column {
    id: root
    property var report: null
    property int year: new Date().getFullYear()
    property string today: ""
    property int firstDay: 1
    property string note: ""
    property var formatValue: value => String(value)
    signal opened(var selection)
    visible: !!report?.calendar || !!report?.rhythm
    spacing: Theme.spacingXL
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    Column {
        width: parent.width
        spacing: Theme.spacingM
        visible: !!root.report?.calendar
        SectionTitle { width: parent.width; title: root.tr("Every day"); note: root.note }
        YearCalendar {
            width: parent.width
            year: root.year
            values: root.report?.calendar ?? []
            firstDay: root.firstDay
            today: root.today
            formatValue: root.formatValue
            onOpened: key => root.opened({kind: "day", anchor: key})
        }
    }
    Column {
        width: parent.width
        spacing: Theme.spacingM
        visible: !!root.report?.rhythm
        SectionTitle { width: parent.width; title: root.tr("When"); note: root.note || root.tr("Average for each hour of the week.") }
        RhythmGrid { width: parent.width; rhythm: root.report?.rhythm ?? null; firstDay: root.firstDay; formatValue: root.formatValue }
    }
}
