// All pages in one place, grouped by source. The marker slides to the chosen page; narrow windows keep the icons only.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Pages.js" as Pages

Item {
    id: root
    objectName: "digitalActivitySidebar"
    property string page: "overview"
    property bool compact: false
    // {page: reason} for sources that are not recording; the row carries a dot and the reason as its tooltip.
    property var alerts: ({})
    signal requested(string page)
    readonly property var rows: Pages.GROUPS.reduce((all, group, index) => all
        .concat(index === 0 ? [] : [{heading: group.label, last: group.id === "settings"}])
        .concat(group.pages.map(page => ({page: page}))), [])
    readonly property int currentRow: rows.findIndex(row => row.page === page)
    readonly property real rowHeight: Theme.buttonHeightXS
    readonly property real headingHeight: compact ? Theme.spacingL + 1 : Theme.fontSizeSmall + Theme.spacingL + Theme.spacingXS
    // The last divider takes the free height, which keeps Settings at the bottom edge.
    readonly property real restHeight: Math.max(Theme.spacingL, height - rows.reduce((sum, row) => sum + (row.page ? rowHeight : row.last ? 0 : headingHeight), 0))
    implicitWidth: compact ? 52 : Theme.fontSizeMedium * 13.2
    Accessible.role: Accessible.PageTabList
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function focusRow(from, step) {
        for (let index = from + step; index >= 0 && index < rows.length; index += step) {
            if (!rows[index].page) continue;
            list.itemAt(index).children[0].forceActiveFocus(Qt.TabFocusReason);
            return;
        }
    }

    DFlickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: column.height
        showScrollBar: false

        Rectangle {
            id: marker
            objectName: "digitalActivitySidebarMarker"
            // A repeater reports its count before its items exist, so this waits for the items themselves.
            readonly property Item target: root.currentRow >= 0 && list.created > root.currentRow ? list.itemAt(root.currentRow) : null
            property bool placed: false
            visible: target !== null
            y: target?.y ?? 0
            width: parent.width
            height: root.rowHeight
            radius: Math.min(height / 2, Theme.cornerRadius * 0.6)
            color: Theme.withAlpha(Theme.primary, 0.15)
            onYChanged: if (target && !placed) Qt.callLater(() => { marker.placed = true; })
            Behavior on y { enabled: marker.placed && root.visible && !DCommon.Style.reduceMotion; Settle {} }
        }
        Column {
            id: column
            width: parent.width
            Repeater {
                id: list
                property int created: 0
                model: root.rows
                onItemAdded: created++
                onItemRemoved: created--
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool isPage: modelData.page !== undefined
                    readonly property var info: isPage ? Pages.PAGES[modelData.page] : null
                    readonly property bool selected: isPage && modelData.page === root.page
                    readonly property string alert: isPage ? root.alerts[modelData.page] ?? "" : ""
                    width: column.width
                    height: isPage ? root.rowHeight : modelData.last ? root.restHeight : root.headingHeight

                    T.AbstractButton {
                        id: button
                        visible: row.isPage
                        enabled: row.isPage
                        anchors.fill: parent
                        objectName: row.isPage ? "digitalActivityPage_" + row.modelData.page : ""
                        hoverEnabled: true
                        focusPolicy: row.selected ? Qt.StrongFocus : Qt.ClickFocus
                        text: row.isPage ? root.tr(row.info.label) : ""
                        Accessible.role: Accessible.PageTab
                        Accessible.name: text
                        Accessible.description: row.alert
                        Accessible.selected: row.selected
                        onClicked: root.requested(row.modelData.page)
                        Keys.onDownPressed: root.focusRow(row.index, 1)
                        Keys.onUpPressed: root.focusRow(row.index, -1)
                        readonly property string tipText: [root.compact ? text : "", row.alert].filter(part => part).join("\n")
                        readonly property bool explains: (hovered || visualFocus) && tipText !== ""
                        onExplainsChanged: explains ? tip.show(tipText, button, 0, 0, "right") : tip.hide()
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        Rectangle {
                            anchors.fill: parent
                            radius: marker.radius
                            visible: button.hovered && !row.selected || button.down
                            color: Theme.withAlpha(Theme.surfaceText, button.down ? 0.1 : Ink.hover)
                        }
                        FocusRing { visible: button.visualFocus; radius: marker.radius }
                        DIcon {
                            id: icon
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: root.compact ? (button.width - width) / 2 : Theme.spacingM
                            name: row.info?.icon ?? ""
                            size: Theme.iconSizeSmall + 2
                            filled: row.selected
                            color: Theme.withAlpha(Theme.surfaceText, row.selected || button.hovered ? 1 : 0.72)
                        }
                        StyledText {
                            horizontalAlignment: Text.AlignLeft
                            visible: !root.compact
                            anchors.left: icon.right
                            anchors.leftMargin: Theme.spacingS + 2
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.spacingM + (dot.visible ? dot.width : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            text: button.text
                            wrapMode: Text.NoWrap
                            font.weight: row.selected ? Theme.fontWeightMedium : Theme.fontWeight
                            color: Theme.withAlpha(Theme.surfaceText, row.selected || button.hovered ? 1 : 0.72)
                        }
                        Rectangle {
                            id: dot
                            visible: row.alert !== ""
                            anchors.right: parent.right
                            anchors.rightMargin: root.compact ? 9 : Theme.spacingM
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: root.compact ? -8 : 0
                            width: 6; height: 6; radius: 3
                            color: Theme.warning
                        }
                    }
                    Caption {
                        visible: !row.isPage && !root.compact && text !== ""
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.spacingM
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Theme.spacingXS + 1
                        text: row.modelData.heading ? root.tr(row.modelData.heading) : ""
                        color: Theme.withAlpha(Theme.surfaceText, 0.5)
                    }
                    Rectangle {
                        visible: !row.isPage && root.compact && !row.modelData.last
                        anchors.centerIn: parent
                        width: parent.width - Theme.spacingL
                        height: Theme.outlineWidth
                        color: Theme.withAlpha(Theme.surfaceText, Ink.line)
                    }
                }
            }
        }
    }
    DTooltipV2 { id: tip }
}
