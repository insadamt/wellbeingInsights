// Date choice in one click: a day, a week, a month or a year applies at once; a range applies on its second day.
// Arrow keys move, Enter picks, Page Up and Down change the month. Depends on Calendar.js.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Calendar.js" as Calendar
import "Ink.js" as Ink
import "Presentation.js" as Dates

FocusScope {
    id: root
    property string pluginId: "wellbeingInsights"
    property string today: Dates.dateKey(new Date())
    // Last day that can be picked; forms move it past today for renewals and yearly plans.
    property string latest: today
    // Forms ask for one day, so the range presets go.
    property bool ranges: true
    property int firstDay: 1
    property var selection: ({kind: "day", anchor: today})
    property string shownMonth: today
    property string cursor: today
    property string hovered: ""
    property string rangeStart: ""
    property bool ranged: false
    readonly property string kind: ranged ? "custom" : selection.kind === "custom" || selection.kind === "all" ? "day" : selection.kind
    readonly property bool coarse: kind === "month" || kind === "year"
    readonly property int shownYear: Number(shownMonth.slice(0, 4))
    readonly property int firstYear: Math.floor(shownYear / 12) * 12
    signal chosen(var selection)
    signal cancelled()
    implicitWidth: Theme.fontSizeMedium * 22
    implicitHeight: body.implicitHeight + Theme.spacingM * 2
    function tr(text) { return I18n.trFor(pluginId, text); }

    function begin(next) {
        selection = next;
        ranged = next.kind === "custom";
        rangeStart = "";
        hovered = "";
        cursor = (next.kind === "custom" ? next.end : next.anchor) || today;
        shownMonth = cursor;
    }
    function pick(key) {
        if (key > latest) return;
        if (!ranged) { chosen({kind: kind, anchor: key}); return; }
        if (rangeStart === "") { rangeStart = key; cursor = key; return; }
        chosen({kind: "custom", start: key < rangeStart ? key : rangeStart, end: key < rangeStart ? rangeStart : key});
    }
    function preset(days) { chosen({kind: "custom", start: Calendar.shiftDay(today, 1 - days), end: today}); }
    function turn(direction) {
        const next = Calendar.shiftMonth(shownMonth, direction * (kind === "year" ? 144 : kind === "month" ? 12 : 1));
        if (canTurn(direction)) shownMonth = next;
    }
    function canTurn(direction) {
        const next = Calendar.shiftMonth(shownMonth, direction * (kind === "year" ? 144 : kind === "month" ? 12 : 1));
        return direction < 0 ? Number(next.slice(0, 4)) >= 2 : coarse ? next.slice(0, 4) <= latest.slice(0, 4) || kind === "year" && firstYear + 12 <= Number(latest.slice(0, 4)) : next.slice(0, 7) <= latest.slice(0, 7);
    }
    function moveCursor(offset) {
        let next = kind === "month" ? Calendar.shiftMonth(cursor, offset) : kind === "year" ? Calendar.shiftMonth(cursor, offset * 12) : Calendar.shiftDay(cursor, offset);
        if (next > latest) next = latest;
        cursor = next;
        shownMonth = next;
    }
    // What a day would select, so a week lights up as one piece and a range previews its end.
    function marked(key) {
        if (ranged) {
            if (rangeStart === "") return selection.kind === "custom" && key >= selection.start && key <= selection.end;
            const end = hovered || cursor;
            return key >= (end < rangeStart ? end : rangeStart) && key <= (end < rangeStart ? rangeStart : end);
        }
        return Calendar.highlighted(key, selection, firstDay);
    }
    function endpoint(key) {
        if (ranged) return rangeStart !== "" ? key === rangeStart || key === hovered : key === selection.start || key === selection.end;
        return kind === "day" && key === selection.anchor;
    }

    Keys.onEscapePressed: event => { root.cancelled(); event.accepted = true; }
    Keys.onLeftPressed: moveCursor(I18n.isRtl ? 1 : -1)
    Keys.onRightPressed: moveCursor(I18n.isRtl ? -1 : 1)
    Keys.onUpPressed: moveCursor(coarse ? -4 : -7)
    Keys.onDownPressed: moveCursor(coarse ? 4 : 7)
    Keys.onReturnPressed: pick(cursor)
    Keys.onEnterPressed: pick(cursor)
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_PageUp && event.key !== Qt.Key_PageDown) return;
        turn(event.key === Qt.Key_PageUp ? -1 : 1);
        event.accepted = true;
    }

    component Cell: Item {
        id: cell
        property string key: ""
        property string label: ""
        property bool faded: false
        property bool isMarked: false
        property bool isEnd: false
        property bool isNow: false
        readonly property bool open: key <= root.latest
        signal picked()
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.selected: isMarked
        Accessible.onPressAction: picked()
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Theme.cornerRadius / 2
            color: cell.isEnd ? Theme.primary : Theme.withAlpha(Theme.surfaceText, cell.isMarked ? 0.14 : cellPointer.containsMouse && cell.open ? Ink.hover : 0)
            border.width: root.activeFocus && root.cursor === cell.key && !cell.isEnd ? Theme.outlineWidth : 0
            border.color: Theme.withAlpha(Theme.surfaceText, 0.7)
        }
        StyledText {
            anchors.centerIn: parent
            text: cell.label
            font.pixelSize: Theme.fontSizeSmall + 1
            font.weight: cell.isNow || cell.isMarked ? Theme.fontWeightMedium : Theme.fontWeight
            font.features: ({tnum: 1})
            wrapMode: Text.NoWrap
            color: cell.isEnd ? Theme.onPrimary : Theme.withAlpha(Theme.surfaceText, !cell.open ? 0.22 : cell.faded ? Ink.tertiary : 1)
        }
        Rectangle {
            visible: cell.isNow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            width: 4; height: 4; radius: 2
            color: cell.isEnd ? Theme.onPrimary : Theme.surfaceText
        }
        MouseArea {
            id: cellPointer
            anchors.fill: parent
            enabled: cell.open
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: root.hovered = containsMouse ? cell.key : root.hovered === cell.key ? "" : root.hovered
            onClicked: { root.cursor = cell.key; cell.picked(); }
        }
    }

    Column {
        id: body
        x: Theme.spacingM
        y: Theme.spacingM
        width: root.width - Theme.spacingM * 2
        spacing: Theme.spacingS

        Item {
            width: parent.width
            height: Theme.buttonHeightXS
            StyledText {
                anchors.left: parent.left
                anchors.leftMargin: Theme.spacingXS
                anchors.verticalCenter: parent.verticalCenter
                text: root.kind === "year" ? root.firstYear + " – " + (root.firstYear + 11) : root.kind === "month" ? String(root.shownYear)
                    : Dates.parseDate(root.shownMonth)?.toLocaleDateString(Qt.locale(), "MMMM yyyy") ?? ""
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.NoWrap
            }
            Row {
                anchors.right: parent.right
                DActionButton { iconName: I18n.isRtl ? "chevron_right" : "chevron_left"; enabled: root.canTurn(-1); focusPolicy: Qt.NoFocus; Accessible.name: root.tr("Earlier"); onClicked: root.turn(-1) }
                DActionButton { iconName: I18n.isRtl ? "chevron_left" : "chevron_right"; enabled: root.canTurn(1); focusPolicy: Qt.NoFocus; Accessible.name: root.tr("Later"); onClicked: root.turn(1) }
            }
        }
        // ===== Days =====
        Grid {
            id: days
            visible: !root.coarse
            width: parent.width
            columns: 7
            Repeater {
                model: root.coarse ? 0 : 7
                Caption {
                    required property int index
                    width: days.width / 7
                    height: Theme.fontSizeSmall + Theme.spacingS
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.locale().dayName((root.firstDay + index) % 7, Locale.ShortFormat).slice(0, 2)
                }
            }
            Repeater {
                model: root.coarse ? [] : Calendar.cells(root.shownMonth, root.firstDay)
                Cell {
                    required property var modelData
                    width: days.width / 7
                    height: Theme.buttonHeightXS
                    key: modelData.key
                    label: String(modelData.day)
                    faded: !modelData.inMonth
                    isMarked: root.marked(key)
                    isEnd: root.endpoint(key)
                    isNow: key === root.today
                    onPicked: root.pick(key)
                }
            }
        }
        // ===== Months or years =====
        Grid {
            id: coarseGrid
            visible: root.coarse
            width: parent.width
            columns: 4
            Repeater {
                model: root.coarse ? 12 : 0
                Cell {
                    required property int index
                    readonly property int length: root.kind === "year" ? 4 : 7
                    width: coarseGrid.width / 4
                    height: Theme.buttonHeightS + Theme.spacingXS
                    key: root.kind === "year" ? String(root.firstYear + index).padStart(4, "0") + "-01-01" : String(root.shownYear).padStart(4, "0") + "-" + String(index + 1).padStart(2, "0") + "-01"
                    label: root.kind === "year" ? String(root.firstYear + index) : Dates.parseDate(key)?.toLocaleDateString(Qt.locale(), "MMM") ?? ""
                    isEnd: key.slice(0, length) === (root.selection.anchor ?? "").slice(0, length)
                    isNow: key.slice(0, length) === root.today.slice(0, length)
                    onPicked: root.pick(key)
                }
            }
        }
        // ===== Range =====
        Rectangle { visible: root.ranges; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line) }
        Flow {
            visible: root.ranges
            width: parent.width
            spacing: Theme.spacingXS
            Repeater {
                model: [7, 30, 90]
                DButton {
                    required property int modelData
                    focusPolicy: Qt.NoFocus
                    buttonHeight: Theme.buttonHeightXXS
                    minimumWidth: 0
                    horizontalPadding: Theme.spacingS
                    variant: "text"
                    text: root.tr("%1 days").arg(modelData)
                    tooltipText: root.tr("Last %1 days").arg(modelData)
                    onClicked: root.preset(modelData)
                }
            }
            DButton {
                objectName: "digitalActivityRangeToggle"
                focusPolicy: Qt.NoFocus
                buttonHeight: Theme.buttonHeightXXS
                minimumWidth: 0
                horizontalPadding: Theme.spacingS
                iconName: "date_range"
                iconSize: Theme.iconSizeSmall
                variant: root.ranged ? "tonal" : "text"
                text: root.ranged ? root.rangeStart === "" ? root.tr("Pick the first day") : root.tr("Pick the last day") : root.tr("Range")
                onClicked: { root.ranged = !root.ranged; root.rangeStart = ""; root.shownMonth = root.cursor; }
            }
        }
    }
}
