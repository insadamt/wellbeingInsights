// The one place where the period is chosen: size, date, and the current page's filters on the right.
// The date opens a one-click calendar. Depends on SegmentedControl, FilterMenu and DatePicker.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Presentation.js" as Dates

Item {
    id: root
    objectName: "digitalActivityPeriodBar"
    property string pluginId: "wellbeingInsights"
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property string today: Dates.dateKey(new Date())
    property int firstDay: 1
    property Component filters: null
    // False on pages without a period; `views` then stands in its place.
    property bool showsPeriod: true
    property Component views: null
    readonly property bool compact: width < Theme.fontSizeMedium * 40
    readonly property var kinds: [
        {value: "day", label: tr("Day"), tip: tr("Day") + "  D", objectName: "digitalActivityPeriod_day"},
        {value: "week", label: tr("Week"), tip: tr("Week") + "  W", objectName: "digitalActivityPeriod_week"},
        {value: "month", label: tr("Month"), tip: tr("Month") + "  M", objectName: "digitalActivityPeriod_month"},
        {value: "year", label: tr("Year"), tip: tr("Year") + "  Y", objectName: "digitalActivityPeriod_year"},
        {value: "all", label: tr("All"), tip: tr("All time") + "  A", objectName: "digitalActivityPeriod_all"}
    ]
    readonly property var bounds: Dates.selectionBounds(selection, today, firstDay)
    readonly property var presentBounds: Dates.selectionBounds({kind: selection.kind === "custom" ? "day" : selection.kind, anchor: today}, today, firstDay)
    readonly property bool present: selection.kind === "all" || bounds?.start === presentBounds?.start && bounds?.end === presentBounds?.end
    readonly property alias pickerOpen: popup.opened
    readonly property alias pickerCreated: pickerLoader.active
    signal selectionRequested(var selection)
    // The flow keeps its last height once its filter is gone, so the filter itself decides whether there is a second row.
    readonly property real filterHeight: filters !== null ? filterFlow.implicitHeight : 0
    // Filters that do not fit beside the period take a second row. The button back to now counts before it shows, so
    // stepping away from today never moves them.
    readonly property bool wraps: compact || filterHeight > 0 && Theme.spacingM + filterLoader.implicitWidth > width
        - (showsPeriod ? periodRow.width + (back.visible ? 0 : back.implicitWidth + periodRow.spacing) : viewsLoader.active ? viewsLoader.width : 0)
    implicitHeight: wraps ? periodRow.height + (filterHeight > 0 ? filterHeight + Theme.spacingS : 0) : Math.max(periodRow.height, filterHeight)
    function tr(text) { return I18n.trFor(pluginId, text); }

    function choose(kind) {
        if (kind === selection.kind) return;
        // Leaving a range or all time keeps its last day, so zooming never jumps to an unrelated date.
        const anchor = selection.kind === "custom" ? selection.end : selection.anchor;
        selectionRequested(kind === "all" ? {kind: "all", anchor: anchor || today} : {kind: kind, anchor: anchor || today});
    }
    function step(direction) {
        if (selection.kind === "all") return;
        const next = Dates.shifted(selection, direction);
        if (Dates.validSelection(next, today)) selectionRequested(next);
    }
    function goToPresent() { if (!present) selectionRequested({kind: selection.kind === "custom" ? "day" : selection.kind, anchor: today}); }
    function openPicker() { pickerLoader.active = true; pickerLoader.item.begin(selection); popup.open(); }
    function closePicker() { popup.close(); }

    Loader { id: viewsLoader; anchors.left: parent.left; active: !root.showsPeriod && root.views !== null; sourceComponent: root.views }
    Row {
        id: periodRow
        anchors.left: parent.left
        visible: root.showsPeriod
        height: Theme.buttonHeightXS + 2
        spacing: Theme.spacingS
        SegmentedControl {
            id: segments
            objectName: "digitalActivityPeriod"
            visible: !root.compact
            options: root.kinds
            value: root.selection.kind
            onChosen: value => root.choose(value)
        }
        FilterMenu {
            visible: root.compact
            menuName: "digitalActivityPeriodMenu"
            label: root.tr("Period")
            filters: false
            options: root.kinds.concat(root.selection.kind === "custom" ? [{value: "custom", label: root.tr("Range")}] : [])
            value: root.selection.kind
            onChosen: value => root.choose(value)
        }
        Rectangle {
            id: stepper
            visible: root.selection.kind !== "all"
            width: stepRow.width
            height: parent.height
            radius: Math.min(height / 2, Theme.cornerRadius)
            color: "transparent"
            border.width: Theme.outlineWidth
            border.color: Theme.withAlpha(Theme.surfaceText, Ink.strongLine * 0.8)
            Row {
                id: stepRow
                height: parent.height
                DActionButton {
                    objectName: "digitalActivityEarlier"
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: Theme.iconSizeSmall + 2
                    iconColor: Theme.surfaceText
                    iconName: I18n.isRtl ? "chevron_right" : "chevron_left"
                    enabled: Dates.validSelection(Dates.shifted(root.selection, -1), root.today)
                    tooltipText: root.tr("Earlier") + "  ["
                    Accessible.name: root.tr("Earlier")
                    onClicked: root.step(-1)
                }
                DButton {
                    id: dateButton
                    objectName: "wellbeingPeriodDate"
                    anchors.verticalCenter: parent.verticalCenter
                    buttonHeight: Theme.buttonHeightXS
                    horizontalPadding: Theme.spacingXS + 2
                    variant: "text"
                    textColor: Theme.surfaceText
                    // The widest usual date keeps the arrows still while stepping.
                    minimumWidth: Math.ceil(widest.advanceWidth) + horizontalPadding * 2
                    text: Dates.periodLabel(root.bounds, root.selection.kind, Qt.locale())
                    Accessible.name: root.tr("Choose dates (%1)").arg(text)
                    onClicked: popup.opened ? popup.close() : root.openPicker()
                }
                TextMetrics { id: widest; font.family: Theme.fontFamily; font.pixelSize: Theme.fontSizeMedium; font.weight: Theme.fontWeightMedium; text: root.selection.kind === "day" ? "Wed, 28 Dec 2026" : root.selection.kind === "month" ? "September 2026" : "" }
                DActionButton {
                    objectName: "digitalActivityLater"
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: Theme.iconSizeSmall + 2
                    iconColor: Theme.surfaceText
                    iconName: I18n.isRtl ? "chevron_left" : "chevron_right"
                    enabled: Dates.validSelection(Dates.shifted(root.selection, 1), root.today)
                    tooltipText: root.tr("Later") + "  ]"
                    Accessible.name: root.tr("Later")
                    onClicked: root.step(1)
                }
            }
        }
        DButton {
            id: back
            objectName: "digitalActivityToday"
            anchors.verticalCenter: parent.verticalCenter
            opacity: root.present ? 0 : 1
            visible: opacity > 0 && (!root.compact || !root.present)
            buttonHeight: Theme.buttonHeightXS
            minimumWidth: 0
            horizontalPadding: Theme.spacingS
            variant: "text"
            text: root.selection.kind === "day" || root.selection.kind === "custom" ? root.tr("Today") : root.tr("Current")
            tooltipText: root.tr("Back to now") + "  T"
            onClicked: root.goToPresent()
            Behavior on opacity { Fade {} }
        }
    }
    Flow {
        id: filterFlow
        objectName: "digitalActivityToolbarFilters"
        anchors.right: parent.right
        y: root.wraps ? periodRow.height + Theme.spacingS : 0
        width: root.wraps ? parent.width : Math.min(filterLoader.implicitWidth, Math.max(0, parent.width - (root.showsPeriod ? periodRow.width : viewsLoader.active ? viewsLoader.width : 0) - Theme.spacingM))
        spacing: Theme.spacingS
        Loader { id: filterLoader; sourceComponent: root.filters; active: root.filters !== null }
    }

    Controls.Popup {
        id: popup
        objectName: "digitalActivityFloatingCalendar"
        parent: root.Window.window?.contentItem ?? root
        popupType: Controls.Popup.Item
        focus: true
        modal: true
        dim: false
        padding: 0
        readonly property point origin: { root.width; root.selection; return dateButton.mapToItem(parent, 0, dateButton.height); }
        x: Math.max(Theme.spacingS, Math.min((parent?.width ?? 0) - width - Theme.spacingS, origin.x + dateButton.width / 2 - width / 2))
        y: Math.max(Theme.spacingS, Math.min((parent?.height ?? 0) - height - Theme.spacingS, origin.y + Theme.spacingS))
        width: pickerLoader.item?.implicitWidth ?? 0
        height: pickerLoader.item?.implicitHeight ?? 0
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
        onOpened: pickerLoader.item?.forceActiveFocus()
        onClosed: { pickerLoader.active = false; dateButton.forceActiveFocus(); }
        enter: Transition {
            Fade { from: 0; to: 1 }
            Settle { property: "scale"; from: 0.96; to: 1; quick: true }
        }
        exit: Transition {
            Fade { to: 0; quick: true }
        }
        transformOrigin: Controls.Popup.Top
        background: Rectangle {
            radius: Theme.cornerRadius
            color: Theme.surfaceContainerHigh
            border.width: Theme.outlineWidth
            border.color: Theme.withAlpha(Theme.surfaceText, Ink.strongLine)
        }
        contentItem: Loader {
            id: pickerLoader
            active: false
            sourceComponent: DatePicker {
                objectName: "digitalActivityDatePicker"
                pluginId: root.pluginId
                today: root.today
                firstDay: root.firstDay
                onChosen: next => { root.selectionRequested(next); popup.close(); }
                onCancelled: popup.close()
            }
        }
    }
}
