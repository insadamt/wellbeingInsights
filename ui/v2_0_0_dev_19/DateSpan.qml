// The days an activity period or a bill covers. How long comes first (a month, a year, still running), so most forms
// need one date only; the last day is asked for only when it is neither. Dates are typed or picked in a calendar.
// Depends on DatePicker.qml and AiFormat.js.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Column {
    id: root
    // "bill" or "period"
    property string kind: "period"
    property string today: ""
    property int firstDay: 1
    property bool busy: false
    // "month", "year" or "other" for a bill; "open" or "closed" for a period.
    property string span: kind === "bill" ? "month" : "open"
    readonly property bool asksEnd: span === "other" || span === "closed"
    readonly property string start: startField.text.trim()
    readonly property string end: span === "month" ? Ai.cycleEnd(start, 1) : span === "year" ? Ai.cycleEnd(start, 12) : span === "open" ? "" : endField.text.trim()
    readonly property string problem: !Ai.validDate(start) ? tr("Enter the first day") : asksEnd && !Ai.validDate(end) ? tr("Enter the last day") : asksEnd && end < start ? tr("It ends before it starts") : ""
    readonly property bool valid: problem === ""
    // Field the open calendar fills: "start", "end" or none.
    property string picking: ""
    signal accepted()
    spacing: Theme.spacingM
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    function begin(first, last) {
        picking = "";
        startField.text = first ?? "";
        endField.text = last ?? "";
        span = kind === "period" ? last ? "closed" : "open" : !last || last === Ai.cycleEnd(first, 1) ? "month" : last === Ai.cycleEnd(first, 12) ? "year" : "other";
    }
    function choose(next) {
        // Asking for the last day starts from what was just shown, not from an empty field.
        if ((next === "other" || next === "closed") && !Ai.validDate(endField.text)) endField.text = end || today;
        span = next;
        if (!asksEnd && picking === "end") picking = "";
    }
    function pick(which) {
        const field = which === "end" ? endField : startField;
        if (picking === which) { closePicker(); return; }
        calendar.begin({kind: "day", anchor: Ai.validDate(field.text) ? field.text : Ai.validDate(start) ? start : today});
        picking = which;
        calendar.forceActiveFocus();
    }
    // The field takes the keys back, so the next Escape reaches the sheet.
    function closePicker() {
        const field = picking === "end" ? endField : startField;
        picking = "";
        field.forceActiveFocus();
    }

    component DayField: Field {
        id: day
        property string which: "start"
        width: root.asksEnd ? (row.width - row.spacing) / 2 : row.width
        placeholderText: "YYYY-MM-DD"
        maximumLength: 10
        isError: text !== "" && (!Ai.validDate(text.trim()) || which === "end" && Ai.validDate(root.start) && text.trim() < root.start)
        enabled: !root.busy
        onAccepted: root.accepted()
        trailingContent: Component {
            DActionButton {
                objectName: day.which === "end" ? "aiFormEndCalendar" : "aiFormStartCalendar"
                iconName: "calendar_month"
                iconSize: Theme.iconSizeSmall + 2
                iconColor: root.picking === day.which ? Theme.primary : Theme.surfaceText
                tooltipText: root.tr("Calendar")
                Accessible.name: tooltipText
                enabled: !root.busy
                onClicked: root.pick(day.which)
            }
        }
    }

    SegmentedControl {
        objectName: "aiDateSpan"
        width: parent.width
        fill: true
        enabled: !root.busy
        options: root.kind === "bill" ? [{value: "month", label: root.tr("One month")}, {value: "year", label: root.tr("One year")}, {value: "other", label: root.tr("Other dates")}]
            : [{value: "open", label: root.tr("Still in use")}, {value: "closed", label: root.tr("Ended")}]
        value: root.span
        onChosen: value => root.choose(value)
    }
    Row {
        id: row
        width: parent.width
        spacing: Theme.spacingM
        DayField { id: startField; objectName: "aiFormStart"; which: "start"; labelText: root.asksEnd ? root.tr("From") : root.tr("Starts on") }
        DayField { id: endField; objectName: "aiFormEnd"; which: "end"; visible: root.asksEnd; labelText: root.tr("Until") }
    }
    Rectangle {
        width: parent.width
        height: visible ? calendar.implicitHeight : 0
        visible: root.picking !== ""
        radius: Theme.cornerRadius * 0.6
        color: Theme.withAlpha(Theme.surfaceText, 0.045)
        DatePicker {
            id: calendar
            objectName: "aiDatePicker"
            width: parent.width
            today: root.today
            latest: "9999-12-31"
            firstDay: root.firstDay
            ranges: false
            onChosen: next => {
                const field = root.picking === "end" ? endField : startField;
                field.text = next.anchor;
                root.closePicker();
            }
            onCancelled: root.closePicker()
        }
    }
    Caption {
        objectName: "aiDateSummary"
        width: parent.width
        visible: root.valid
        text: {
            const days = Ai.dayCount(root.start, root.end, root.today);
            const range = Ai.rangeLabel(root.start, root.end, root.tr("today"));
            return days === 0 ? root.tr("From %1").arg(Ai.dateLabel(root.start)) : range + "  ·  " + root.tr(days === 1 ? "%1 day" : "%1 days").arg(Ai.count(days));
        }
    }
}
