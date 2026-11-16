// Compact period segments and date navigation keep selection visible; depends on DMS controls and lazy CalendarPicker drafts.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Presentation.js" as Dates

Column {
    id: root
    property string pluginId: "wellbeingInsights"
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property var report: null
    property string today: Dates.dateKey(new Date())
    property int firstDay: 1
    property bool live: true
    property bool editorOpen: false
    property bool immediate: false
    property var calendarDraft: null
    readonly property bool calendarCreated: picker.calendar !== null
    property real maximumCalendarHeight: 420
    readonly property var kinds: ["day", "week", "month", "year", "all", "custom"]
    readonly property alias focusTarget: chips
    readonly property int motionDuration: live && !immediate && !DCommon.Style.reduceMotion ? Theme.shortDuration * 2 : 0
    signal selectionRequested(var selection)
    spacing: Theme.spacingS
    onSelectionChanged: chips.currentIndex = Math.max(0, kinds.indexOf(selection.kind))
    onLiveChanged: if (!live) cancelEditor()

    function openEditor(kind) {
        const next = Object.assign({}, selection, {kind: kind || selection.kind});
        if (next.kind === "custom" && !next.start) {
            next.start = report?.current.start || today;
            next.end = report?.current.end > today ? today : report?.current.end || today;
        }
        calendarDraft = next;
        editorOpen = true;
        if (picker.calendar) { picker.calendar.begin(next); picker.calendar.forceActiveFocus(); }
    }
    function resetEditor() {
        editorOpen = false;
        calendarDraft = null;
        chips.currentIndex = Math.max(0, kinds.indexOf(selection.kind));
    }
    function cancelEditor() {
        if (!editorOpen) return;
        editorOpen = false;
        chips.currentIndex = Math.max(0, kinds.indexOf(selection.kind));
        if (live) {
            if (selection.kind === "all") chips.requestFocus(false, Qt.OtherFocusReason);
            else calendarButton.forceActiveFocus();
        }
    }

    DButtonGroup {
        id: chips
        width: parent.width
        maximumWidth: parent.width
        fillWidth: true
        size: "small"
        buttonPadding: width < 480 ? Theme.spacingXS : Theme.spacingM
        checkEnabled: false
        currentIndex: Math.max(0, root.kinds.indexOf(root.selection.kind))
        model: [I18n.trFor(root.pluginId, "Day"), I18n.trFor(root.pluginId, "Week"), I18n.trFor(root.pluginId, "Month"), I18n.trFor(root.pluginId, "Year"), I18n.trFor(root.pluginId, "All time"), I18n.trFor(root.pluginId, "Custom")]
        onSelectionChanged: (index, selected) => {
            if (!selected) return;
            const kind = root.kinds[index];
            if (kind === "custom") { root.openEditor(kind); return; }
            root.editorOpen = false;
            root.selectionRequested(Object.assign({}, root.selection, {kind: kind}));
        }
    }
    Row {
        width: parent.width
        spacing: Theme.spacingS
        visible: root.selection.kind !== "all"
        DActionButton { id: previousButton; iconName: "chevron_left"; enabled: Dates.validSelection(Dates.shifted(root.selection, -1), root.today); tooltipText: I18n.trFor(root.pluginId, "Previous period"); onClicked: root.selectionRequested(Dates.shifted(root.selection, -1)) }
        DButton {
            id: calendarButton
            objectName: "wellbeingPeriodDate"
            width: Math.max(0, parent.width - previousButton.width - nextButton.width - todayButton.width - parent.spacing * 3)
            maximumWidth: width
            text: Dates.periodLabel(Dates.selectionBounds(root.selection, root.today, root.firstDay), root.selection.kind, Qt.locale())
            tooltipText: text
            Accessible.name: I18n.trFor(root.pluginId, "Choose dates: %1").arg(text)
            iconName: "calendar_month"
            variant: "tonal"
            buttonHeight: Theme.buttonHeightXS
            onClicked: root.editorOpen ? root.cancelEditor() : root.openEditor(root.selection.kind)
        }
        DActionButton { id: nextButton; iconName: "chevron_right"; enabled: Dates.validSelection(Dates.shifted(root.selection, 1), root.today); tooltipText: I18n.trFor(root.pluginId, "Next period"); onClicked: root.selectionRequested(Dates.shifted(root.selection, 1)) }
        DActionButton { id: todayButton; iconName: "today"; tooltipText: I18n.trFor(root.pluginId, "Current period"); onClicked: { root.cancelEditor(); root.selectionRequested(root.selection.kind === "custom" ? {kind: "custom", start: root.today, end: root.today} : {kind: root.selection.kind, anchor: root.today}); } }
    }
    Item {
        id: reveal
        width: parent.width
        height: root.editorOpen ? picker.calendar?.implicitHeight ?? 0 : 0
        opacity: root.editorOpen ? 1 : 0
        clip: true
        visible: height > 0
        Behavior on height { enabled: root.motionDuration > 0; NumberAnimation { duration: root.motionDuration; easing.type: Easing.OutCubic } }
        Behavior on opacity { enabled: root.motionDuration > 0; NumberAnimation { duration: root.motionDuration; easing.type: Easing.OutCubic } }
        Loader {
            id: picker
            readonly property CalendarPicker calendar: item as CalendarPicker
            active: root.editorOpen || reveal.height > 0
            width: parent.width
            height: calendar?.implicitHeight ?? 0
            onLoaded: { calendar.begin(root.calendarDraft || root.selection); calendar.forceActiveFocus(); }
            sourceComponent: CalendarPicker {
                pluginId: root.pluginId
                today: root.today
                firstDay: root.firstDay
                maximumHeight: root.maximumCalendarHeight
                enabled: root.editorOpen
                onApplied: next => { root.editorOpen = false; root.selectionRequested(next); calendarButton.forceActiveFocus(); }
                onCancelled: root.cancelEditor()
            }
        }
    }
}
