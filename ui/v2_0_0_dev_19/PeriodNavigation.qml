// Responsive period segments and date stepper keep selection visible; depends on DMS controls and lazy CalendarPicker drafts.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import qs.Common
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
    property bool compactSelector: false
    property bool embedded: false
    readonly property bool usePeriodDropdown: compactSelector && width < Theme.fontSizeMedium * 31
    property var calendarDraft: null
    property Item calendarTrigger: null
    readonly property bool calendarCreated: picker.calendar !== null
    readonly property Item popupHost: root.Window.window?.contentItem ?? root
    property real maximumCalendarHeight: 460
    readonly property var kinds: ["day", "week", "month", "year", "all", "custom"]
    readonly property var currentPeriod: selection.kind === "custom" ? {kind: "custom", start: today, end: today} : {kind: selection.kind, anchor: today}
    readonly property var selectedBounds: Dates.selectionBounds(selection, today, firstDay)
    readonly property var currentBounds: Dates.selectionBounds(currentPeriod, today, firstDay)
    readonly property alias focusTarget: chips
    readonly property string dateLabel: Dates.periodLabel(selectedBounds, selection.kind, Qt.locale())
    readonly property real dateButtonWidth: Math.ceil(dateTextMetrics.advanceWidth) + Theme.iconSizeMedium + Theme.spacingM * 3
    readonly property real dateControlsWidth: dateButtonWidth + previousButton.width + nextButton.width
        + todayButton.width + dateNav.spacing * 3
    // Page filters live inside the toolbar so every page keeps them in the same place.
    property alias filters: filterFlow.children
    // Flow only measures visible children, so its height is the honest answer even when filters hide per section.
    readonly property bool hasFilters: filterFlow.implicitHeight > 0
    readonly property real filtersWidth: {
        let total = 0, shown = 0;
        for (const item of filterFlow.children) if (item.visible) { total += item.width; shown++; }
        return total + Math.max(0, shown - 1) * filterFlow.spacing;
    }
    // Filters join the period row when everything fits, and drop to their own row otherwise.
    readonly property bool inlineFilters: hasFilters && singleRow && !usePeriodDropdown
        && width - 2 * Theme.spacingS >= chips.implicitWidth + filtersWidth + Theme.spacingM * 2
            + (selection.kind !== "all" ? dateControlsWidth : 0)
    property int singleRowMinimum: 740
    property int periodControlsWidth: 420
    readonly property bool singleRow: !embedded && width - 2 * Theme.spacingS >= singleRowMinimum
        && (selection.kind === "all" || width - 2 * Theme.spacingS >= dateControlsWidth + periodControlsWidth)

    TextMetrics {
        id: dateTextMetrics
        text: root.dateLabel
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
    }
    signal selectionRequested(var selection)
    spacing: Theme.spacingS
    onSelectionChanged: {
        chips.currentIndex = Math.max(0, kinds.indexOf(selection.kind));
        periodDropdown.currentValue = selection.kind;
    }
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
        else if (calendarTrigger === periodDropdown) periodDropdown.focusTarget.forceActiveFocus();
        else calendarTrigger?.forceActiveFocus();
    }

    function selectPeriod(kind, trigger) {
        if (kind === "custom") { openEditor(kind, trigger); return; }
        editorOpen = false;
        const anchor = selection.kind === "custom" ? selection.end : selection.anchor;
        selectionRequested({kind: kind, anchor: anchor || today});
    }

    Rectangle {
        width: parent.width
        radius: Theme.cornerRadius
        color: root.embedded ? "transparent" : Theme.withAlpha(Theme.surfaceText, 0.045)
        border.width: root.embedded ? 0 : Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, 0.22)
        height: controls.height + (root.embedded ? 0 : Theme.spacingS * 2)
            + (root.hasFilters && !root.inlineFilters ? filterDivider.height + filterFlow.height + Theme.spacingS * 2 : 0)

        Item {
            id: controls
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.embedded ? 0 : Theme.spacingS
            readonly property Item periodControl: root.usePeriodDropdown ? periodDropdown : chips
            height: root.singleRow ? Math.max(periodControl.implicitHeight, dateNav.visible ? dateNav.implicitHeight : 0)
                : periodControl.implicitHeight + (dateNav.visible ? Theme.spacingS + dateNav.implicitHeight : 0)

            DButtonGroup {
                id: chips
                visible: !root.usePeriodDropdown
                anchors.left: parent.left
                anchors.top: parent.top
                width: root.singleRow ? Math.min(implicitWidth, dateNav.visible ? parent.width - dateNav.width - Theme.spacingM : parent.width) : parent.width
                maximumWidth: width
                fillWidth: !root.embedded && (!root.singleRow || root.selection.kind === "all")
                size: "small"
                buttonPadding: width < 480 ? Theme.spacingXS : Theme.spacingM
                checkEnabled: false
                currentIndex: Math.max(0, root.kinds.indexOf(root.selection.kind))
                model: [I18n.trFor(root.pluginId, "Day"), I18n.trFor(root.pluginId, "Week"), I18n.trFor(root.pluginId, "Month"), I18n.trFor(root.pluginId, "Year"), I18n.trFor(root.pluginId, "All time"), I18n.trFor(root.pluginId, "Custom")]
                onSelectionChanged: (index, selected) => {
                    if (selected) root.selectPeriod(root.kinds[index], chips);
                }
            }
            DDropdown {
                id: periodDropdown
                objectName: "digitalActivityExportPeriodDropdown"
                visible: root.usePeriodDropdown
                anchors.left: parent.left
                anchors.top: parent.top
                width: parent.width
                options: chips.model
                optionValues: root.kinds
                currentValue: root.selection.kind
                Accessible.name: I18n.trFor(root.pluginId, "Export period")
                onValueChanged: kind => {
                    root.selectPeriod(kind, periodDropdown);
                    currentValue = root.selection.kind;
                }
            }

            Row {
                id: dateNav
                visible: root.selection.kind !== "all"
                anchors.right: parent.right
                anchors.top: root.singleRow ? parent.top : controls.periodControl.bottom
                anchors.topMargin: root.singleRow ? 0 : Theme.spacingS
                width: root.singleRow ? root.dateControlsWidth : parent.width
                spacing: Theme.spacingXS
                DActionButton {
                    id: previousButton
                    visible: !root.embedded
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: I18n.isRtl ? "chevron_right" : "chevron_left"
                    enabled: !root.editorOpen && Dates.validSelection(Dates.shifted(root.selection, -1), root.today)
                    tooltipText: I18n.trFor(root.pluginId, "Previous period")
                    onClicked: root.selectionRequested(Dates.shifted(root.selection, -1))
                }
                DButton {
                    id: calendarButton
                    objectName: "wellbeingPeriodDate"
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.embedded ? dateNav.width : root.singleRow ? root.dateButtonWidth
                        : Math.max(0, dateNav.width - previousButton.width - nextButton.width - todayButton.width - dateNav.spacing * 3)
                    text: root.dateLabel
                    Accessible.name: I18n.trFor(root.pluginId, "Choose dates (%1)").arg(text)
                    tooltipText: root.editorOpen ? "" : Accessible.name
                    iconName: "calendar_month"
                    variant: root.editorOpen ? "filled" : "tonal"
                    buttonHeight: Theme.buttonHeightXS
                    onClicked: root.editorOpen ? root.cancelEditor() : root.openEditor(root.selection.kind)
                }
                DActionButton {
                    id: nextButton
                    visible: !root.embedded
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: I18n.isRtl ? "chevron_left" : "chevron_right"
                    enabled: !root.editorOpen && Dates.validSelection(Dates.shifted(root.selection, 1), root.today)
                    tooltipText: I18n.trFor(root.pluginId, "Next period")
                    onClicked: root.selectionRequested(Dates.shifted(root.selection, 1))
                }
                DButton {
                    id: todayButton
                    visible: !root.embedded
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.usePeriodDropdown ? "" : root.selection.kind === "day" || root.selection.kind === "custom"
                        ? I18n.trFor(root.pluginId, "Today") : I18n.trFor(root.pluginId, "Current")
                    iconName: root.usePeriodDropdown ? "today" : ""
                    width: root.usePeriodDropdown ? previousButton.width : implicitWidth
                    horizontalPadding: root.usePeriodDropdown ? Theme.spacingXS : Theme.spacingM
                    Accessible.name: tooltipText
                    tooltipText: root.selection.kind === "day" || root.selection.kind === "custom" ? I18n.trFor(root.pluginId, "Go to today") : I18n.trFor(root.pluginId, "Go to the current period")
                    enabled: !root.editorOpen && (root.selectedBounds?.start !== root.currentBounds?.start || root.selectedBounds?.end !== root.currentBounds?.end)
                    buttonHeight: Theme.buttonHeightXS
                    variant: "text"
                    onClicked: root.selectionRequested(root.currentPeriod)
                }
            }
        }
        Rectangle {
            id: filterDivider
            visible: root.hasFilters && !root.inlineFilters
            anchors.top: controls.bottom
            anchors.topMargin: Theme.spacingS
            anchors.left: parent.left
            anchors.right: parent.right
            height: Theme.outlineWidth
            color: Theme.withAlpha(Theme.outline, 0.18)
        }
        Flow {
            id: filterFlow
            objectName: "digitalActivityToolbarFilters"
            readonly property real inset: root.embedded ? 0 : Theme.spacingS
            x: root.inlineFilters ? inset + chips.width + Theme.spacingM : inset
            y: root.inlineFilters ? controls.y + (controls.height - height) / 2 : filterDivider.y + filterDivider.height + Theme.spacingS
            width: root.inlineFilters ? root.filtersWidth + 1 : parent.width - inset * 2
            spacing: Theme.spacingS
        }
    }

    Controls.Popup {
        id: calendarPopup
        objectName: "digitalActivityFloatingCalendar"
        parent: root.popupHost
        popupType: Controls.Popup.Item
        visible: root.editorOpen
        focus: true
        modal: true
        dim: false
        padding: 0
        margins: edge
        background: null
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
        readonly property real edge: Theme.spacingS
        readonly property Item trigger: root.calendarTrigger ?? calendarButton
        readonly property point triggerTop: trigger.mapToItem(root.popupHost, 0, 0)
        readonly property real viewportWidth: root.popupHost.width
        readonly property real viewportHeight: root.popupHost.height
        readonly property real preferredWidth: (root.calendarDraft?.kind ?? root.selection.kind) === "custom"
            ? Theme.fontSizeMedium * 46 : Theme.fontSizeMedium * 32
        width: Math.max(0, Math.min(preferredWidth, viewportWidth - edge * 2))
        height: picker.calendar?.implicitHeight ?? 0
        x: Math.max(edge, Math.min(viewportWidth - width - edge,
            I18n.isRtl ? triggerTop.x : triggerTop.x + trigger.width - width))
        y: {
            const below = triggerTop.y + trigger.height + edge;
            const above = triggerTop.y - height - edge;
            return below + height <= viewportHeight - edge ? below
                : above >= edge ? above : Math.max(edge, viewportHeight - height - edge);
        }
        onOpened: picker.calendar?.forceActiveFocus()
        onClosed: if (root.editorOpen) root.cancelEditor()

        contentItem: Loader {
            id: picker
            readonly property CalendarPicker calendar: item as CalendarPicker
            active: root.editorOpen
            width: calendarPopup.width
            onLoaded: {
                calendar.begin(root.calendarDraft || root.selection);
                calendar.forceActiveFocus();
            }
            sourceComponent: CalendarPicker {
                pluginId: root.pluginId
                today: root.today
                firstDay: root.firstDay
                maximumHeight: Math.max(0, Math.min(root.maximumCalendarHeight, calendarPopup.viewportHeight - 2 * calendarPopup.edge))
                color: Theme.surfaceContainerHigh
                onApplied: next => { root.editorOpen = false; root.selectionRequested(next); root.restoreEditorFocus(); }
                onCancelled: root.cancelEditor()
            }
        }
    }
}
