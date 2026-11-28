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
    property Item calendarTrigger: null
    readonly property bool calendarCreated: picker.calendar !== null
    property real maximumCalendarHeight: 420
    readonly property var kinds: ["day", "week", "month", "year", "all", "custom"]
    readonly property var currentPeriod: selection.kind === "custom" ? {kind: "custom", start: today, end: today} : {kind: selection.kind, anchor: today}
    readonly property var selectedBounds: Dates.selectionBounds(selection, today, firstDay)
    readonly property var currentBounds: Dates.selectionBounds(currentPeriod, today, firstDay)
    readonly property alias focusTarget: chips
    readonly property int motionDuration: live && !immediate && !DCommon.Style.reduceMotion ? Theme.shortDuration * 2 : 0
    signal selectionRequested(var selection)
    spacing: Theme.spacingS
    onSelectionChanged: chips.currentIndex = Math.max(0, kinds.indexOf(selection.kind))
    onLiveChanged: if (!live) cancelEditor()

    function openEditor(kind, trigger = calendarButton) {
        const next = Object.assign({}, selection, {kind: kind || selection.kind});
        if (next.kind === "custom") {
            // Seed a new range from the visible selection, even while its report is still loading.
            const bounds = selection.kind === "all" ? report?.current : selectedBounds;
            next.start = bounds?.start || today;
            next.end = bounds?.end > today ? today : bounds?.end || today;
        }
        calendarTrigger = trigger;
        calendarDraft = next;
        editorOpen = true;
        if (picker.calendar) { picker.calendar.begin(next); picker.calendar.forceActiveFocus(); }
    }
    function resetEditor() {
        editorOpen = false;
        calendarDraft = null;
        calendarTrigger = null;
        chips.currentIndex = Math.max(0, kinds.indexOf(selection.kind));
    }
    function cancelEditor() {
        if (!editorOpen) return;
        editorOpen = false;
        chips.currentIndex = Math.max(0, kinds.indexOf(selection.kind));
        if (live) restoreEditorFocus();
    }
    function restoreEditorFocus() {
        if (calendarTrigger === chips) chips.requestFocus(false, Qt.OtherFocusReason);
        else calendarTrigger?.forceActiveFocus();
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
            if (kind === "custom") { root.openEditor(kind, chips); return; }
            root.editorOpen = false;
            const anchor = root.selection.kind === "custom" ? root.selection.end : root.selection.anchor;
            root.selectionRequested({kind: kind, anchor: anchor || root.today});
        }
    }
    Row {
        width: parent.width
        spacing: Theme.spacingS
        visible: root.selection.kind !== "all"
        DActionButton { id: previousButton; iconName: I18n.isRtl ? "chevron_right" : "chevron_left"; enabled: !root.editorOpen && Dates.validSelection(Dates.shifted(root.selection, -1), root.today); tooltipText: I18n.trFor(root.pluginId, "Previous period"); onClicked: root.selectionRequested(Dates.shifted(root.selection, -1)) }
        DButton {
            id: calendarButton
            objectName: "wellbeingPeriodDate"
            width: Math.max(0, parent.width - previousButton.width - nextButton.width - todayButton.width - parent.spacing * 3)
            maximumWidth: width
            text: Dates.periodLabel(root.selectedBounds, root.selection.kind, Qt.locale())
            tooltipText: I18n.trFor(root.pluginId, "Choose dates (%1)").arg(text)
            Accessible.name: tooltipText
            iconName: "calendar_month"
            variant: "tonal"
            buttonHeight: Theme.buttonHeightXS
            onClicked: root.editorOpen ? root.cancelEditor() : root.openEditor(root.selection.kind)
        }
        DActionButton { id: nextButton; iconName: I18n.isRtl ? "chevron_left" : "chevron_right"; enabled: !root.editorOpen && Dates.validSelection(Dates.shifted(root.selection, 1), root.today); tooltipText: I18n.trFor(root.pluginId, "Next period"); onClicked: root.selectionRequested(Dates.shifted(root.selection, 1)) }
        DButton {
            id: todayButton
            text: root.selection.kind === "day" || root.selection.kind === "custom" ? I18n.trFor(root.pluginId, "Today") : I18n.trFor(root.pluginId, "Current")
            tooltipText: root.selection.kind === "day" || root.selection.kind === "custom" ? I18n.trFor(root.pluginId, "Go to today") : I18n.trFor(root.pluginId, "Go to the current period")
            enabled: !root.editorOpen && (root.selectedBounds?.start !== root.currentBounds?.start || root.selectedBounds?.end !== root.currentBounds?.end)
            buttonHeight: Theme.buttonHeightXS
            variant: "text"
            onClicked: root.selectionRequested(root.currentPeriod)
        }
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
                onApplied: next => { root.editorOpen = false; root.selectionRequested(next); root.restoreEditorFocus(); }
                onCancelled: root.cancelEditor()
            }
        }
    }
}
