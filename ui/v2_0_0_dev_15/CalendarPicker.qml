// Draft-based visual date/range editor with custom presets; depends on CalendarGrid and DMS form controls.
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
    property real maximumHeight: 460
    readonly property bool twoMonths: draft.kind === "custom" && width >= 600 && mode === "days"
    readonly property bool valid: Dates.validSelection(draft, today)
    readonly property string previousLabel: mode === "years" ? I18n.trFor(pluginId, "Previous years") : mode === "months" ? I18n.trFor(pluginId, "Previous year") : I18n.trFor(pluginId, "Previous month")
    readonly property string nextLabel: mode === "years" ? I18n.trFor(pluginId, "Next years") : mode === "months" ? I18n.trFor(pluginId, "Next year") : I18n.trFor(pluginId, "Next month")
    implicitHeight: Math.min(maximumHeight, editor.implicitHeight + footer.implicitHeight + pad * 2 + Theme.spacingM)
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, 0.3)
    signal applied(var selection)
    signal cancelled()

    function begin(selection) {
        draft = Object.assign({}, selection);
        displayMonth = (selection.kind === "custom" ? selection.start : selection.anchor) || today;
        mode = selection.kind === "month" ? "months" : selection.kind === "year" ? "years" : "days";
    }
    function choose(key) { draft = Calendar.choose(draft, key); }
    function applyPresetDays(daysBack) {
        const start = Calendar.shiftDay(today, -daysBack);
        draft = {kind: "custom", start: start, end: today};
        displayMonth = start;
    }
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
        if (valid) applied(Object.assign({}, draft));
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
            Flow {
                width: parent.width
                spacing: Theme.spacingXS
                visible: root.draft.kind === "custom"
                DButton { buttonHeight: Theme.buttonHeightXS; variant: "tonal"; text: I18n.trFor(root.pluginId, "Last 7 days"); onClicked: root.applyPresetDays(6) }
                DButton { buttonHeight: Theme.buttonHeightXS; variant: "tonal"; text: I18n.trFor(root.pluginId, "Last 30 days"); onClicked: root.applyPresetDays(29) }
                DButton {
                    buttonHeight: Theme.buttonHeightXS; variant: "tonal"
                    text: I18n.trFor(root.pluginId, "This month")
                    onClicked: {
                        const start = root.today.slice(0, 7) + "-01";
                        root.draft = {kind: "custom", start: start, end: root.today};
                        root.displayMonth = start;
                    }
                }
            }
            Item {
                width: parent.width
                height: Math.max(navRow.implicitHeight, rangeSummary.implicitHeight)
                Row {
                    id: navRow
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.spacingXS
                    DActionButton { iconName: I18n.isRtl ? "chevron_right" : "chevron_left"; enabled: !!root.adjacentMonth(-1); tooltipText: root.previousLabel; onClicked: root.moveMonth(-1) }
                    DButton { buttonHeight: Theme.buttonHeightXS; text: Dates.parseDate(root.displayMonth).toLocaleDateString(Qt.locale(), "MMMM"); tooltipText: I18n.trFor(root.pluginId, "Choose month"); Accessible.name: tooltipText + " (" + text + ")"; variant: "text"; onClicked: root.mode = "months" }
                    DButton { buttonHeight: Theme.buttonHeightXS; text: root.displayMonth.slice(0, 4); tooltipText: I18n.trFor(root.pluginId, "Choose year"); Accessible.name: tooltipText + " (" + text + ")"; variant: "text"; onClicked: root.mode = "years" }
                    DActionButton { iconName: I18n.isRtl ? "chevron_left" : "chevron_right"; enabled: !!root.adjacentMonth(1); tooltipText: root.nextLabel; onClicked: root.moveMonth(1) }
                }
                StyledText {
                    id: rangeSummary
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.draft.kind === "custom" && parent.width - navRow.implicitWidth > Theme.fontSizeMedium * 10
                    text: root.draft.end ? Dates.periodLabel(root.draft, "custom", Qt.locale()) : I18n.trFor(root.pluginId, "Choose an end date")
                    color: Theme.primary
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Theme.fontWeightMedium
                }
            }
            Row {
                width: parent.width
                spacing: Theme.spacingM
                visible: root.mode === "days"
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
                visible: root.mode !== "days"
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

        }
    }
    Item {
        id: footer
        anchors.bottom: parent.bottom
        width: parent.width
        height: Math.max(utilityRow.implicitHeight, commitRow.implicitHeight)
        Row {
            id: utilityRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXS
            DButton { buttonHeight: Theme.buttonHeightXS; text: I18n.trFor(root.pluginId, "Today"); variant: "text"; onClicked: { root.draft = root.draft.kind === "custom" ? {kind: "custom", start: root.today, end: root.today} : {kind: root.draft.kind, anchor: root.today}; root.displayMonth = root.today; } }
        }
        Row {
            id: commitRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingS
            DButton { buttonHeight: Theme.buttonHeightXS; text: I18n.trFor(root.pluginId, "Cancel"); variant: "text"; onClicked: root.cancelled() }
            DButton { buttonHeight: Theme.buttonHeightXS; text: I18n.trFor(root.pluginId, "Apply"); variant: "filled"; enabled: root.valid; onClicked: root.apply() }
        }
    }
}
