// DMS-styled day grid with range highlights; days after `latest` (today by default) are disabled.
// Depends on Calendar helpers.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Calendar.js" as Calendar
import "Presentation.js" as Dates

Column {
    id: root
    property string displayMonth: Dates.dateKey(new Date())
    property string today: Dates.dateKey(new Date())
    // Bill and account forms pass "9999-12-31" so future renewal dates can be picked.
    property string latest: today
    property int firstDay: 1
    property var draft: ({kind: "day", anchor: today})
    property string focusKey: draft.anchor || draft.start || today
    readonly property var days: Calendar.cells(displayMonth, firstDay)
    readonly property string tabKey: days.some(day => day.key === focusKey && day.inMonth) ? focusKey : days.find(day => day.inMonth)?.key ?? ""
    signal chosen(string key)
    signal browse(string key)
    spacing: Theme.spacingXS

    function moveFocus(key, offset) {
        let next = Calendar.shiftDay(key, offset);
        if (next > latest) next = latest;
        focusKey = next;
        if (!days.some(day => day.key === next)) browse(next);
        Qt.callLater(() => {
            const index = root.days.findIndex(day => day.key === root.focusKey);
            const item = index >= 0 ? dayItems.itemAt(index)?.button : null;
            if (!item) return;
            item.forceActiveFocus();
            let scroll = root.parent;
            while (scroll && typeof scroll.revealRange !== "function") scroll = scroll.parent;
            if (scroll) {
                const top = item.mapToItem(scroll.contentItem, 0, 0).y;
                scroll.revealRange(top, top + item.height);
            }
        });
    }

    Row {
        id: weekday
        width: parent.width
        Repeater {
            model: 7
            StyledText {
                required property int index
                width: weekday.width / 7
                horizontalAlignment: Text.AlignHCenter
                text: Qt.locale().dayName((root.firstDay + index + 6) % 7 + 1, Locale.ShortFormat)
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
            }
        }
    }
    Grid {
        id: grid
        width: parent.width
        columns: 7
        spacing: Theme.spacingXS
        Repeater {
            id: dayItems
            model: root.days
            Item {
                id: dayCell
                required property var modelData
                required property int index
                readonly property alias button: dayButton
                readonly property bool highlighted: Calendar.highlighted(modelData.key, root.draft, root.firstDay)
                readonly property bool endpoint: highlighted && (
                    root.draft.kind === "day" && modelData.key === root.draft.anchor
                    || root.draft.kind === "custom" && (modelData.key === root.draft.start || modelData.key === root.draft.end))
                width: (grid.width - grid.spacing * 6) / 7
                height: Theme.buttonHeightXS

                Rectangle {
                    anchors.fill: parent
                    visible: dayCell.highlighted && !dayCell.endpoint
                    radius: Theme.cornerRadius
                    color: Theme.withAlpha(Theme.primary, 0.14)
                }
                DButton {
                    id: dayButton
                    anchors.fill: parent
                    buttonHeight: Theme.buttonHeightXS
                    text: String(dayCell.modelData.day)
                    variant: dayCell.endpoint ? "filled" : "text"
                    opacity: dayCell.modelData.inMonth ? 1 : 0.45
                    enabled: dayCell.modelData.key <= root.latest && !!Dates.parseDate(dayCell.modelData.key)
                    focusPolicy: activeFocus || dayCell.modelData.key === root.tabKey ? Qt.StrongFocus : Qt.ClickFocus
                    tooltipText: Dates.parseDate(dayCell.modelData.key)?.toLocaleDateString(Qt.locale(), Locale.LongFormat) ?? ""
                    Accessible.name: tooltipText
                    Accessible.selected: dayCell.highlighted
                    onClicked: { root.focusKey = dayCell.modelData.key; root.chosen(dayCell.modelData.key); }
                    Keys.onLeftPressed: root.moveFocus(dayCell.modelData.key, I18n.isRtl ? 1 : -1)
                    Keys.onRightPressed: root.moveFocus(dayCell.modelData.key, I18n.isRtl ? -1 : 1)
                    Keys.onUpPressed: root.moveFocus(dayCell.modelData.key, -7)
                    Keys.onDownPressed: root.moveFocus(dayCell.modelData.key, 7)
                    Rectangle {
                        anchors.fill: parent
                        color: "transparent"
                        radius: height / 2
                        border.width: dayCell.modelData.key === root.today ? Theme.outlineWidth : 0
                        border.color: Theme.primary
                    }
                }
            }
        }
    }
}
