// Displays the extended physical keyboard and extra codes with one Tab stop per cluster.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "KeyboardLayout.js" as Layout

DCard {
    id: root
    property var counts: ({})
    property bool observed: false
    readonly property real peak: Math.max(1, ...Object.values(counts))
    readonly property var extras: Layout.extras(counts)
    property int mainRow: 0
    property int mainColumn: 0
    property int extraColumn: 0
    implicitHeight: body.implicitHeight + pad * 2
    objectName: "digitalActivityHeatmap"

    function moveMain(row, index, horizontal, vertical, source) {
        const nextRow = Math.min(Layout.rows.length - 1, Math.max(0, row + vertical));
        const keys = rows.itemAt(nextRow)?.keys;
        if (!keys) return;
        let target = null;
        if (horizontal) {
            for (let candidate = index + horizontal; candidate >= 0 && candidate < keys.count; candidate += horizontal) {
                if (keys.itemAt(candidate).enabled) { target = keys.itemAt(candidate); break; }
            }
        } else {
            let closest = Infinity;
            for (let candidate = 0; candidate < keys.count; candidate++) {
                const key = keys.itemAt(candidate);
                const distance = Math.abs(key.x + key.width / 2 - source.x - source.width / 2);
                if (key.enabled && distance < closest) { target = key; closest = distance; }
            }
        }
        if (target) target.forceActiveFocus(Qt.TabFocusReason);
    }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingM
        StyledText {
            text: I18n.trFor("wellbeingInsights", "Keyboard heatmap")
            color: root.contentColor
            font.weight: Theme.fontWeightMedium
        }
        Flickable {
            id: board
            width: parent.width
            height: keyboard.implicitHeight
            contentWidth: keyboard.width
            contentHeight: height
            clip: true
            flickableDirection: Flickable.HorizontalFlick
            interactive: contentWidth > width
            Column {
                id: keyboard
                width: Math.max(board.width, 564)
                spacing: 3
                LayoutMirroring.enabled: false
                LayoutMirroring.childrenInherit: true
                Repeater {
                    id: rows
                    model: Layout.rows
                    Row {
                        id: row
                        required property int index
                        required property var modelData
                        readonly property alias keys: keyCells
                        readonly property int rowIndex: index
                        width: keyboard.width
                        height: implicitHeight
                        spacing: 2
                        Repeater {
                            id: keyCells
                            model: row.modelData
                            KeyboardKey {
                                id: key
                                required property int index
                                required property var modelData
                                code: modelData[0]
                                legend: modelData[1]
                                visible: true
                                opacity: code ? 1 : 0
                                enabled: code > 0
                                Accessible.ignored: !enabled
                                width: (keyboard.width / 23.8) * (modelData[2] ?? 1) - row.spacing
                                height: implicitHeight
                                peak: root.peak
                                count: root.observed ? (root.counts[code] ?? 0) : null
                                tabStop: root.mainRow === row.rowIndex && root.mainColumn === index
                                onMove: (horizontal, vertical) => root.moveMain(row.rowIndex, index, horizontal, vertical, key)
                                onActiveFocusChanged: if (activeFocus) {
                                    root.mainRow = row.rowIndex;
                                    root.mainColumn = index;
                                    if (x < board.contentX) board.contentX = x;
                                    if (x + width > board.contentX + board.width) board.contentX = x + width - board.width;
                                }
                            }
                        }
                    }
                }
            }
        }
        StyledText {
            text: I18n.trFor("wellbeingInsights", "Media & other keys")
            color: root.mutedColor
            font.pixelSize: Theme.fontSizeSmall
        }
        Flow {
            width: parent.width
            spacing: Theme.spacingXS
            Repeater {
                id: extraKeys
                model: root.extras
                KeyboardKey {
                    required property int index
                    required property var modelData
                    code: modelData[0]
                    legend: modelData[1]
                    width: Math.max(46, legend.length * (Theme.fontSizeSmall - 3) * 0.65 + 14)
                    peak: root.peak
                    count: root.observed ? (root.counts[code] ?? 0) : null
                    tabStop: index === root.extraColumn
                    onActiveFocusChanged: if (activeFocus) root.extraColumn = index
                    onMove: (horizontal, vertical) => {
                        const step = horizontal || vertical * Math.max(1, Math.floor(parent.width / width));
                        extraKeys.itemAt(Math.max(0, Math.min(extraKeys.count - 1, index + step)))?.forceActiveFocus(Qt.TabFocusReason);
                    }
                }
            }
        }
    }
}
