// Chooses the days of a CSV export with the same calendar as everywhere else, then asks where to save it.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Presentation.js" as Dates

Sheet {
    id: root
    objectName: "archiveExportSheet"
    property string today: ""
    property int firstDay: 1
    property var selection: ({kind: "month", anchor: today})
    readonly property var bounds: selection.kind === "all" ? {start: "0001-01-01", end: today} : Dates.selectionBounds(selection, today, firstDay)
    signal chosen(var range)
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    title: tr("Export app usage")
    primaryName: "archiveExportCsv"
    primaryText: tr("Save as…")
    onAboutToShow: choose({kind: "month", anchor: today})
    onAccepted: { const range = bounds; close(); chosen({start: range.start, end: range.end}); }
    function choose(next) { selection = next; calendar.begin(next.kind === "all" ? {kind: "day", anchor: today} : next); }

    SegmentedControl {
        objectName: "archiveExportPeriod"
        width: parent.width
        fill: true
        segmentPadding: Theme.spacingS
        options: [{value: "day", label: root.tr("Day")}, {value: "week", label: root.tr("Week")}, {value: "month", label: root.tr("Month")}, {value: "year", label: root.tr("Year")}, {value: "all", label: root.tr("All")}]
        value: root.selection.kind
        onChosen: value => root.choose({kind: value, anchor: root.selection.anchor ?? root.selection.end ?? root.today})
    }
    Rectangle {
        width: parent.width
        height: visible ? calendar.implicitHeight : 0
        visible: root.selection.kind !== "all"
        radius: Theme.cornerRadius * 0.6
        color: Theme.withAlpha(Theme.surfaceText, Ink.fill)
        DatePicker { id: calendar; width: parent.width; today: root.today; firstDay: root.firstDay; onChosen: next => root.choose(next); onCancelled: root.dismiss() }
    }
    FigureTable {
        width: parent.width
        widest: 1
        fair: false
        figures: [{label: root.tr("Days"), value: root.selection.kind === "all" ? root.tr("All time") : Dates.periodLabel(root.bounds, root.selection.kind, Qt.locale())}, {label: root.tr("Contents"), value: root.tr("Daily time per app")}, {label: root.tr("Format"), value: "CSV"}]
    }
}
