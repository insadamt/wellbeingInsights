// Inline month calendar for the account forms' From and Until fields: shows the chosen range, lets
// future days be picked (renewals, annual plans) and pages by month. Typing a date still works; this
// only fills the field. Depends on CalendarGrid, Calendar.js and AiFormat.js.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "Calendar.js" as Calendar

DCard {
    id: root
    objectName: "aiDatePicker"
    property string today: ""
    property string start: ""
    property string end: ""
    property string target: "start"
    property string displayMonth: today
    signal picked(string key)
    signal closed()
    readonly property string selected: target === "end" ? end : start
    readonly property bool hasRange: Ai.validDate(start) && Ai.validDate(end) && end >= start
    color: Theme.surfaceContainerHighest
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    pad: Theme.spacingM
    implicitHeight: body.implicitHeight + pad * 2

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    // Opens on the month of the field being edited, or of the other end when it is still empty.
    function show(which) {
        target = which;
        const key = [selected, which === "end" ? start : end, today].find(value => Ai.validDate(value));
        displayMonth = key;
    }

    Keys.onEscapePressed: event => { root.closed(); event.accepted = true; }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingS
        RowLayout {
            width: parent.width
            spacing: Theme.spacingXS
            DActionButton {
                iconName: "chevron_left"
                tooltipText: root.tr("Previous month")
                Accessible.name: tooltipText
                onClicked: root.displayMonth = Calendar.shiftMonth(root.displayMonth, -1)
            }
            StyledText {
                objectName: "aiDatePickerMonth"
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Ai.parseKey(root.displayMonth)?.toLocaleDateString(Qt.locale(), "MMMM yyyy") ?? ""
                font.weight: Theme.fontWeightMedium
            }
            DActionButton {
                iconName: "chevron_right"
                tooltipText: root.tr("Next month")
                Accessible.name: tooltipText
                onClicked: root.displayMonth = Calendar.shiftMonth(root.displayMonth, 1)
            }
            DActionButton {
                objectName: "aiDatePickerClose"
                iconName: "close"
                tooltipText: root.tr("Close calendar")
                Accessible.name: tooltipText
                onClicked: root.closed()
            }
        }
        CalendarGrid {
            id: grid
            objectName: "aiDatePickerGrid"
            width: parent.width
            today: root.today
            latest: "9999-12-31"
            displayMonth: root.displayMonth
            draft: root.hasRange ? {kind: "custom", start: root.start, end: root.end}
                                 : {kind: "day", anchor: Ai.validDate(root.selected) ? root.selected : ""}
            focusKey: Ai.validDate(root.selected) ? root.selected : root.today
            onChosen: key => root.picked(key)
            onBrowse: key => root.displayMonth = key
        }
        StyledText {
            width: parent.width
            text: root.tr(root.target === "end" ? "Choose the last day" : "Choose the first day")
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
