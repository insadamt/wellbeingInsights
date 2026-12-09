// From/Until fields of the activity-period and bill forms. Dates can be typed (YYYY-MM-DD) or picked
// in an inline calendar; quick chips fill common ranges, and a bill's end can follow its billing cycle
// (one month or one year) until it is edited by hand. A readable summary confirms what was entered.
// Depends on AiDatePicker.qml and AiFormat.js.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Column {
    id: root
    property string kind: "period"
    property string today: ""
    property string initialStart: ""
    property string initialEnd: ""
    property bool busy: false
    // Months a bill covers; while the end is the one this filled in, changing the start moves it.
    property int cycleMonths: 0
    property string autoEnd: ""
    readonly property bool openEnd: kind === "period"
    readonly property string startText: start.text.trim()
    readonly property string endText: end.text.trim()
    readonly property string startError: !Ai.validDate(startText) ? tr("Use YYYY-MM-DD") : ""
    readonly property string endError: {
        if (openEnd && endText === "") return "";
        if (!Ai.validDate(endText)) return tr("Use YYYY-MM-DD");
        return !startError && endText < startText ? tr("Ends before it starts") : "";
    }
    readonly property bool valid: startError === "" && endError === ""
    readonly property alias pickerOpen: pickerLoader.active
    signal accepted()
    spacing: Theme.spacingS

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function openPicker(which) {
        if (pickerLoader.active && pickerLoader.item.target === which) { closePicker(); return; }
        pickerLoader.active = true;
        pickerLoader.item.show(which);
    }
    function closePicker() { pickerLoader.active = false; }
    function setRange(first, last) {
        start.text = first;
        end.text = last;
        autoEnd = "";
        cycleMonths = 0;
    }
    function followCycle(months) {
        cycleMonths = months;
        if (months <= 0) return;
        if (!Ai.validDate(startText)) start.text = today;
        if (endText === "" || endText === autoEnd) {
            autoEnd = Ai.cycleEnd(startText, months);
            end.text = autoEnd;
        }
    }
    function pick(key) {
        if (pickerLoader.item.target === "end") {
            end.text = key;
            autoEnd = "";
            closePicker();
            return;
        }
        start.text = key;
        if (cycleMonths > 0 && (endText === "" || endText === autoEnd)) {
            followCycle(cycleMonths);
            closePicker();
        } else if (!openEnd && (endText === "" || endText < key)) {
            pickerLoader.item.show("end");
        } else {
            if (endText !== "" && endText < key) end.text = "";
            closePicker();
        }
    }
    function handleEscape() {
        if (!pickerLoader.active) return false;
        closePicker();
        return true;
    }

    Row {
        width: parent.width
        spacing: Theme.spacingS
        DTextField {
            id: start
            objectName: "aiFormStart"
            width: (parent.width - parent.spacing) / 2
            labelText: root.tr("From")
            placeholderText: "YYYY-MM-DD"
            text: root.initialStart
            maximumLength: 10
            isError: text !== "" && root.startError !== ""
            supportingText: isError ? root.startError : ""
            enabled: !root.busy
            onAccepted: root.accepted()
            trailingContent: Component {
                DActionButton {
                    objectName: "aiFormStartCalendar"
                    iconName: "calendar_month"
                    iconSize: Theme.iconSizeSmall
                    tooltipText: root.tr("Pick the first day")
                    Accessible.name: tooltipText
                    enabled: !root.busy
                    onClicked: root.openPicker("start")
                }
            }
        }
        DTextField {
            id: end
            objectName: "aiFormEnd"
            width: (parent.width - parent.spacing) / 2
            labelText: root.tr(root.openEnd ? "Until (empty: ongoing)" : "Until")
            placeholderText: root.openEnd ? root.tr("Ongoing") : "YYYY-MM-DD"
            text: root.initialEnd
            maximumLength: 10
            isError: text !== "" && root.endError !== ""
            supportingText: isError ? root.endError : ""
            enabled: !root.busy
            onAccepted: root.accepted()
            // DTextField reports programmatic changes too, so only a different value counts as a manual edit.
            onTextEdited: if (text.trim() !== root.autoEnd) root.autoEnd = ""
            trailingContent: Component {
                DActionButton {
                    objectName: "aiFormEndCalendar"
                    iconName: "event"
                    iconSize: Theme.iconSizeSmall
                    tooltipText: root.tr("Pick the last day")
                    Accessible.name: tooltipText
                    enabled: !root.busy
                    onClicked: root.openPicker("end")
                }
            }
        }
    }
    Loader {
        id: pickerLoader
        width: parent.width
        active: false
        visible: active
        sourceComponent: AiDatePicker {
            today: root.today
            start: root.startText
            end: root.endText
            onPicked: key => root.pick(key)
            onClosed: root.closePicker()
        }
    }
    Flow {
        objectName: "aiDateShortcuts"
        width: parent.width
        spacing: Theme.spacingXS
        Repeater {
            model: root.kind === "bill" ? [
                {id: "thisMonth", label: "This month", run: () => root.setRange(Ai.monthStart(root.today), Ai.monthEnd(root.today))},
                {id: "lastMonth", label: "Last month", run: () => {
                    const key = Ai.shiftDays(Ai.monthStart(root.today), -1);
                    root.setRange(Ai.monthStart(key), key);
                }},
                {id: "month", label: "1 month", run: () => { root.autoEnd = root.endText; root.followCycle(1); }},
                {id: "year", label: "1 year", run: () => { root.autoEnd = root.endText; root.followCycle(12); }}
            ] : [
                {id: "today", label: "Starts today", run: () => start.text = root.today},
                {id: "ongoing", label: "Ongoing", run: () => end.text = ""},
                {id: "untilToday", label: "Until today", run: () => end.text = root.today}
            ]
            DButton {
                required property var modelData
                objectName: "aiDateShortcut_" + modelData.id
                buttonHeight: Theme.buttonHeightXS
                variant: "tonal"
                text: root.tr(modelData.label)
                enabled: !root.busy
                onClicked: modelData.run()
            }
        }
    }
    StyledText {
        objectName: "aiDateSummary"
        width: parent.width
        visible: text !== ""
        text: {
            if (root.startError !== "" || root.endError !== "") return "";
            const days = Ai.dayCount(root.startText, root.endText, root.today);
            const range = Ai.rangeLabel(root.startText, root.endText, root.tr("ongoing"));
            if (root.endText === "")
                return days > 0 ? range + " · " + days + " " + root.tr(days === 1 ? "day so far" : "days so far") : range;
            return range + " · " + days + " " + root.tr(days === 1 ? "day" : "days");
        }
        color: Theme.withAlpha(Theme.surfaceText, 0.62)
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
    }
}
