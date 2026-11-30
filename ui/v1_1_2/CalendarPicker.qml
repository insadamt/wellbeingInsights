// Draft-based visual date/range editor; depends on CalendarGrid and DMS form controls.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Calendar.js" as Calendar
import "Presentation.js" as Dates

DCard {
    id: root
    property string pluginId: "wellbeingInsights"
    property string today: Dates.dateKey(new Date())
    property int firstDay: 1
    property var draft: ({kind: "day", anchor: today})
    property string displayMonth: today
    property string mode: "days"
    property bool typeDates: false
    property string errorText: ""
    property real maximumHeight: 420
    readonly property bool twoMonths: draft.kind === "custom" && width >= 600 && mode === "days"
    readonly property bool valid: Dates.validSelection(draft, today)
    readonly property string previousLabel: mode === "years" ? I18n.trFor(pluginId, "Previous years") : mode === "months" ? I18n.trFor(pluginId, "Previous year") : I18n.trFor(pluginId, "Previous month")
    readonly property string nextLabel: mode === "years" ? I18n.trFor(pluginId, "Next years") : mode === "months" ? I18n.trFor(pluginId, "Next year") : I18n.trFor(pluginId, "Next month")
    implicitHeight: Math.min(maximumHeight, editor.implicitHeight + footer.implicitHeight + pad * 2 + Theme.spacingM)
    signal applied(var selection)
    signal cancelled()

    function begin(selection) {
        draft = Object.assign({}, selection);
        displayMonth = (selection.kind === "custom" ? selection.start : selection.anchor) || today;
        mode = selection.kind === "month" ? "months" : selection.kind === "year" ? "years" : "days";
        typeDates = false;
        errorText = "";
        syncInputs();
    }
    function syncInputs() {
        anchorInput.text = draft.anchor || today;
        startInput.text = draft.start || "";
        endInput.text = draft.end || "";
    }
    function choose(key) { draft = Calendar.choose(draft, key); errorText = ""; syncInputs(); }
    function adjacentMonth(direction) {
        const count = mode === "years" ? 144 : mode === "months" ? 12 : 1;
        const next = Calendar.shiftMonth(displayMonth, direction * count);
        return Dates.parseDate(next) && (mode === "days" ? next <= today : next.slice(0, 4) <= today.slice(0, 4)) ? next : "";
    }
    function moveMonth(direction) {
        const next = adjacentMonth(direction);
        if (next) displayMonth = next;
    }
    function apply() {
        const next = !typeDates ? draft : draft.kind === "custom" ? {kind: "custom", start: startInput.text.trim(), end: endInput.text.trim()} : {kind: draft.kind, anchor: anchorInput.text.trim()};
        if (!Dates.validSelection(next, today)) { errorText = I18n.trFor(pluginId, "Enter valid dates in order, no later than today."); return; }
        applied(Object.assign({}, next));
    }
    function toggleDateInput() {
        typeDates = !typeDates;
        errorText = "";
        if (typeDates) {
            const field = draft.kind === "custom" ? startInput : anchorInput;
            field.forceActiveFocus();
            Qt.callLater(() => {
                const top = field.mapToItem(editorScroll.contentItem, 0, 0).y;
                editorScroll.revealRange(top, top + field.height + errorLabel.implicitHeight);
            });
        }
    }
    Keys.onEscapePressed: event => { root.cancelled(); event.accepted = true; }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
            root.moveMonth(event.key === Qt.Key_PageUp ? -1 : 1);
            event.accepted = true;
        }
    }

    DFlickable {
        id: editorScroll
        width: parent.width
        height: parent.height - footer.implicitHeight - Theme.spacingM
        contentWidth: width
        contentHeight: editor.implicitHeight
        clip: true
        Column {
            id: editor
            width: parent.width
            spacing: Theme.spacingS
            Row {
                spacing: Theme.spacingXS
                visible: !root.typeDates
                DActionButton { iconName: I18n.isRtl ? "chevron_right" : "chevron_left"; enabled: !!root.adjacentMonth(-1); tooltipText: root.previousLabel; onClicked: root.moveMonth(-1) }
                DButton { text: Dates.parseDate(root.displayMonth).toLocaleDateString(Qt.locale(), "MMMM"); tooltipText: I18n.trFor(root.pluginId, "Choose month"); Accessible.name: tooltipText + " (" + text + ")"; variant: "text"; onClicked: root.mode = "months" }
                DButton { text: root.displayMonth.slice(0, 4); tooltipText: I18n.trFor(root.pluginId, "Choose year"); Accessible.name: tooltipText + " (" + text + ")"; variant: "text"; onClicked: root.mode = "years" }
                DActionButton { iconName: I18n.isRtl ? "chevron_left" : "chevron_right"; enabled: !!root.adjacentMonth(1); tooltipText: root.nextLabel; onClicked: root.moveMonth(1) }
            }
            Row {
                width: parent.width
                spacing: Theme.spacingM
                visible: !root.typeDates && root.mode === "days"
                CalendarGrid {
                    width: root.twoMonths ? (parent.width - parent.spacing) / 2 : parent.width
                    displayMonth: root.displayMonth
                    draft: root.draft
                    today: root.today
                    firstDay: root.firstDay
                    onChosen: key => root.choose(key)
                    onBrowse: key => root.displayMonth = key
                }
                CalendarGrid {
                    width: (parent.width - parent.spacing) / 2
                    visible: root.twoMonths
                    displayMonth: Calendar.shiftMonth(root.displayMonth, 1)
                    draft: root.draft
                    today: root.today
                    firstDay: root.firstDay
                    onChosen: key => root.choose(key)
                    onBrowse: key => root.displayMonth = Calendar.shiftMonth(key, -1)
                }
            }
            Grid {
                width: parent.width
                visible: !root.typeDates && root.mode !== "days"
                columns: 3
                spacing: Theme.spacingS
                Repeater {
                    model: 12
                    DButton {
                        required property int index
                        readonly property int year: root.mode === "years" ? Math.max(2, Math.floor(Number(root.displayMonth.slice(0, 4)) / 12) * 12) + index : Number(root.displayMonth.slice(0, 4))
                        readonly property string key: String(year).padStart(4, "0") + "-" + String(root.mode === "years" ? 1 : index + 1).padStart(2, "0") + "-01"
                        readonly property int keyLength: root.mode === "years" ? 4 : 7
                        readonly property bool selected: key.slice(0, keyLength) === (root.draft.start || root.draft.anchor || "").slice(0, keyLength)
                        width: (parent.width - Theme.spacingS * 2) / 3
                        text: root.mode === "years" ? String(year) : Dates.parseDate(key).toLocaleDateString(Qt.locale(), "MMM")
                        enabled: key <= root.today
                        variant: selected ? "tonal" : "text"
                        Accessible.selected: selected
                        onClicked: {
                            root.displayMonth = key;
                            if (root.mode === "years" && root.draft.kind !== "year") root.mode = "months";
                            else { root.choose(key); root.mode = root.draft.kind === "year" ? "years" : "days"; }
                        }
                    }
                }
            }
            StyledText {
                width: parent.width
                visible: root.draft.kind === "custom" && !root.typeDates
                text: root.draft.end ? Dates.periodLabel(root.draft, "custom", Qt.locale()) : I18n.trFor(root.pluginId, "Choose an end date")
                color: Theme.primary
            }
            Row {
                spacing: Theme.spacingS
                DButton { text: I18n.trFor(root.pluginId, "Today"); visible: !root.typeDates; variant: "text"; onClicked: { root.draft = root.draft.kind === "custom" ? {kind: "custom", start: root.today, end: root.today} : {kind: root.draft.kind, anchor: root.today}; root.displayMonth = root.today; root.syncInputs(); } }
                DButton { text: root.typeDates ? I18n.trFor(root.pluginId, "Show calendar") : I18n.trFor(root.pluginId, "Type dates"); variant: "text"; onClicked: root.toggleDateInput() }
            }
            DTextField { id: anchorInput; width: parent.width; visible: root.typeDates && root.draft.kind !== "custom"; labelText: I18n.trFor(root.pluginId, "Date (YYYY-MM-DD)"); onAccepted: root.apply() }
            Row {
                width: parent.width
                visible: root.typeDates && root.draft.kind === "custom"
                spacing: Theme.spacingS
                DTextField { id: startInput; width: (parent.width - parent.spacing) / 2; labelText: I18n.trFor(root.pluginId, "From · YYYY-MM-DD"); onAccepted: root.apply() }
                DTextField { id: endInput; width: (parent.width - parent.spacing) / 2; labelText: I18n.trFor(root.pluginId, "To · YYYY-MM-DD"); onAccepted: root.apply() }
            }
            StyledText { id: errorLabel; width: parent.width; visible: root.errorText !== ""; text: root.errorText; color: Theme.error; wrapMode: Text.WordWrap }
        }
    }
    Row {
        id: footer
        anchors.bottom: parent.bottom
        spacing: Theme.spacingS
        DButton { text: I18n.trFor(root.pluginId, "Apply"); enabled: root.valid || root.typeDates; onClicked: root.apply() }
        DButton { text: I18n.trFor(root.pluginId, "Cancel"); variant: "text"; onClicked: root.cancelled() }
    }
}
