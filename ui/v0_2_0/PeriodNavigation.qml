// Period chips and validated date editing; depends on DMS controls and Format calendar helpers.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

Column {
    id: root
    property string pluginId: "wellbeingInsights"
    property var selection: ({kind: "day", anchor: Format.dateKey(new Date())})
    property var report: null
    property string today: Format.dateKey(new Date())
    property bool editorOpen: false
    property string validationError: ""
    readonly property var kinds: ["day", "week", "month", "year", "custom", "all"]
    readonly property var shiftedNext: Format.shifted(selection, 1)
    readonly property bool hasNext: selection.kind !== "all" && Format.validSelection(shiftedNext, today)
    readonly property bool hasPrevious: selection.kind !== "all" && Format.validSelection(Format.shifted(selection, -1), today)
    readonly property alias focusTarget: chips
    signal selectionRequested(var selection)
    spacing: Theme.spacingM

    onSelectionChanged: { validationError = ""; chips.currentIndex = Math.max(0, kinds.indexOf(selection.kind)); resetEditor(); }

    function resetEditor() {
        anchorInput.text = selection.anchor || today;
        fromInput.text = selection.start || today;
        toInput.text = selection.end || today;
    }

    function editDates() {
        editorOpen = !editorOpen;
        resetEditor();
        if (editorOpen)
            (selection.kind === "custom" ? fromInput : anchorInput).forceActiveFocus();
    }

    function applyDates() {
        const next = Object.assign({}, selection, selection.kind === "custom" ? {start: fromInput.text.trim(), end: toInput.text.trim()} : {anchor: anchorInput.text.trim()});
        if (!Format.validSelection(next, today)) {
            validationError = I18n.trFor(pluginId, "Enter valid dates, in order, no later than today.");
            return;
        }
        validationError = "";
        editorOpen = false;
        selectionRequested(next);
    }

    DFilterChips {
        id: chips
        width: parent.width
        showCheck: false
        showCounts: false
        currentIndex: Math.max(0, root.kinds.indexOf(root.selection.kind))
        model: [I18n.trFor(root.pluginId, "Day"), I18n.trFor(root.pluginId, "Week"), I18n.trFor(root.pluginId, "Month"), I18n.trFor(root.pluginId, "Year"), I18n.trFor(root.pluginId, "Custom"), I18n.trFor(root.pluginId, "All time")]
        onSelectionChanged: index => {
            const kind = root.kinds[index];
            const next = Object.assign({}, root.selection, {kind: kind});
            if (kind === "custom") {
                next.start = root.report?.current.start ?? root.today;
                next.end = root.report?.current.end > root.today ? root.today : root.report?.current.end ?? root.today;
                root.editorOpen = true;
            } else {
                root.editorOpen = false;
            }
            root.selectionRequested(next);
        }
    }

    Row {
        width: parent.width
        spacing: Theme.spacingS
        visible: root.selection.kind !== "all"
        DActionButton {
            iconName: "chevron_left"
            enabled: root.hasPrevious
            tooltipText: I18n.trFor(root.pluginId, "Previous period")
            onClicked: root.selectionRequested(Format.shifted(root.selection, -1))
        }
        DButton {
            width: Math.max(Theme.buttonHeightXS, parent.width - Theme.buttonHeightXS * 2 - todayButton.width - parent.spacing * 3)
            text: root.width < Theme.fontSizeMedium * 35 ? I18n.trFor(root.pluginId, "Dates") : Format.periodLabel(root.report?.current, root.selection.kind, Qt.locale())
            iconName: "calendar_month"
            variant: "tonal"
            buttonHeight: Theme.buttonHeightXS
            tooltipText: I18n.trFor(root.pluginId, "Choose dates")
            onClicked: root.editDates()
        }
        DActionButton {
            iconName: "chevron_right"
            enabled: root.hasNext
            tooltipText: I18n.trFor(root.pluginId, "Next period")
            onClicked: root.selectionRequested(root.shiftedNext)
        }
        DButton {
            id: todayButton
            text: I18n.trFor(root.pluginId, "Today")
            variant: "text"
            buttonHeight: Theme.buttonHeightXS
            onClicked: root.selectionRequested(root.selection.kind === "custom" ? {kind: "custom", start: root.today, end: root.today} : {kind: root.selection.kind, anchor: root.today})
        }
    }

    DCard {
        width: parent.width
        implicitHeight: editor.implicitHeight + pad * 2
        height: implicitHeight
        visible: root.editorOpen && root.selection.kind !== "all"
        Column {
            id: editor
            width: parent.width
            spacing: Theme.spacingS
            DTextField {
                id: anchorInput
                width: parent.width
                visible: root.selection.kind !== "custom"
                labelText: I18n.trFor(root.pluginId, "Date · YYYY-MM-DD")
                onAccepted: root.applyDates()
            }
            Row {
                width: parent.width
                spacing: Theme.spacingS
                visible: root.selection.kind === "custom"
                DTextField {
                    id: fromInput
                    width: (parent.width - parent.spacing) / 2
                    labelText: I18n.trFor(root.pluginId, "From · YYYY-MM-DD")
                    onAccepted: root.applyDates()
                }
                DTextField {
                    id: toInput
                    width: (parent.width - parent.spacing) / 2
                    labelText: I18n.trFor(root.pluginId, "To · YYYY-MM-DD")
                    onAccepted: root.applyDates()
                }
            }
            StyledText {
                visible: root.validationError !== ""
                width: parent.width
                text: root.validationError
                color: Theme.error
                wrapMode: Text.WordWrap
            }
            Row {
                spacing: Theme.spacingS
                DButton { text: I18n.trFor(root.pluginId, "Apply"); onClicked: root.applyDates() }
                DButton { text: I18n.trFor(root.pluginId, "Cancel"); variant: "text"; onClicked: root.editorOpen = false }
            }
        }
    }

    StyledText {
        width: parent.width
        visible: !!root.report?.previous
        text: root.report?.previous ? I18n.trFor(root.pluginId, "vs. %1").arg(Format.periodLabel(root.report.previous, root.selection.kind, Qt.locale())) : ""
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.WordWrap
    }
}
