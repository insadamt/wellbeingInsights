// Displays the extended physical keyboard, intensity legend, and top-keys summary.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "KeyboardLayout.js" as Layout

DCard {
    id: root
    property var counts: ({})
    property bool observed: false
    property bool repeats: false
    property bool extrasExpanded: false
    property int selectedCode: 0
    readonly property var mediaIcons: ({113: "volume_off", 114: "volume_down", 115: "volume_up", 116: "power_settings_new",
        142: "bedtime", 158: "arrow_back", 159: "arrow_forward", 161: "eject", 163: "skip_next", 164: "play_circle",
        165: "skip_previous", 166: "stop", 172: "home", 173: "refresh", 174: "logout", 224: "brightness_low",
        225: "brightness_high", 228: "keyboard", 229: "keyboard", 248: "mic_off"})
    readonly property real total: Object.values(counts).reduce((sum, value) => sum + Number(value), 0)
    onCountsChanged: selectedCode = 0
    readonly property real peak: Math.max(1, ...Object.values(counts))
    readonly property var extras: Layout.extras(counts)
    readonly property var topKeys: {
        if (!observed) return [];
        const legends = {};
        for (const row of Layout.rows) for (const cell of row) if (cell[0] > 0) legends[cell[0]] = cell[1];
        for (const extra of extras) legends[extra[0]] = extra[1];
        return Object.entries(counts)
            .filter(([code, count]) => Number(count) > 0 && legends[Number(code)])
            .sort((a, b) => Number(b[1]) - Number(a[1]))
            .slice(0, 4)
            .map(([code, count]) => ({code: Number(code), legend: legends[Number(code)], count: Number(count)}));
    }
    property int mainRow: 0
    property int mainColumn: 0
    property int extraColumn: 0
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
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
        Item {
            width: parent.width
            readonly property bool split: width < heatmapTitle.implicitWidth + legendRow.implicitWidth + Theme.spacingM
            height: split ? heatmapTitle.implicitHeight + legendRow.implicitHeight + Theme.spacingXS
                : Math.max(heatmapTitle.implicitHeight, legendRow.implicitHeight)
            StyledText {
                id: heatmapTitle
                anchors.left: parent.left
                anchors.top: parent.top
                text: I18n.trFor("wellbeingInsights", "Keyboard heatmap")
                color: root.contentColor
                font.weight: Theme.fontWeightMedium
            }
            Row {
                id: legendRow
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 4
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.trFor("wellbeingInsights", "Less")
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.mutedColor
                }
                Repeater {
                    model: [0, 0.25, 0.5, 0.75, 1.0]
                    Rectangle {
                        required property real modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 9; height: 9
                        radius: 3
                        color: modelData > 0 ? Qt.tint(Theme.surfaceContainerHigh, Theme.withAlpha(Theme.primary, 0.10 + modelData * 0.78)) : Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.outline, 0.35)
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.trFor("wellbeingInsights", "More")
                    font.pixelSize: Theme.fontSizeSmall
                    color: root.mutedColor
                }
            }
        }
        StyledText {
            visible: !root.observed
            width: parent.width
            text: I18n.trFor("wellbeingInsights", "No keyboard activity recorded for this period")
            color: root.mutedColor
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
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
                width: Math.max(board.width, 520)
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
                                height: Math.max(23, Math.min(32, keyboard.width / 25))
                                peak: root.peak
                                selected: root.selectedCode === code
                                onActivated: root.selectedCode = root.selectedCode === code ? 0 : code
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
        Rectangle {
            width: parent.width; height: Theme.outlineWidth
            visible: root.topKeys.length > 0
            color: Theme.withAlpha(Theme.outline, 0.30)
        }
        Row {
            width: parent.width
            visible: root.topKeys.length > 0
            spacing: Theme.spacingS
            StyledText {
                width: parent.width - selectedDetail.width - parent.spacing
                text: root.repeats ? I18n.trFor("wellbeingInsights", "Most repeated keys")
                    : I18n.trFor("wellbeingInsights", "Most pressed keys")
                color: root.mutedColor
                elide: Text.ElideRight
            }
            StyledText {
                id: selectedDetail
                width: Math.min(implicitWidth, parent.width * 0.45)
                text: {
                    if (!root.selectedCode || !root.total) return "";
                    const key = Layout.rows.reduce((keys, row) => keys.concat(row), []).concat(root.extras).find(cell => cell[0] === root.selectedCode);
                    const ratio = (root.counts[root.selectedCode] ?? 0) / root.total * 100;
                    return Number(ratio).toLocaleString(Qt.locale(), "f", 1) + "% · " + (key?.[1] ?? "");
                }
                horizontalAlignment: Text.AlignRight
                color: root.mutedColor
                elide: Text.ElideRight
            }
        }
        Grid {
            id: rankings
            objectName: "digitalActivityKeyboardRankings"
            width: parent.width
            visible: root.topKeys.length > 0
            columns: width >= 440 ? 4 : width >= 220 ? 2 : 1
            spacing: Theme.spacingS
            readonly property real tileWidth: (width - (columns - 1) * spacing) / columns
            Repeater {
                model: root.topKeys
                Rectangle {
                    id: ranking
                    required property int index
                    required property var modelData
                    width: rankings.tileWidth
                    height: rankBody.implicitHeight + Theme.spacingS * 2
                    radius: Math.min(Theme.cornerRadius, 9)
                    color: Theme.withAlpha(Theme.surfaceText, rankHover.hovered || activeFocus ? 0.10 : 0.055)
                    border.width: 1
                    border.color: root.selectedCode === modelData.code || activeFocus
                        ? Theme.primary : Theme.withAlpha(Theme.outline, 0.22)
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.legend + " · " + countLabel.text
                    Accessible.onPressAction: ranking.toggle()
                    function toggle() { root.selectedCode = root.selectedCode === modelData.code ? 0 : modelData.code; }
                    Keys.onSpacePressed: toggle()
                    Keys.onReturnPressed: toggle()
                    HoverHandler { id: rankHover }
                    TapHandler { onTapped: { ranking.forceActiveFocus(Qt.MouseFocusReason); ranking.toggle(); } }
                    Column {
                        id: rankBody
                        x: Theme.spacingS
                        y: Theme.spacingS
                        width: parent.width - x * 2
                        spacing: Theme.spacingXS
                        Item {
                            width: parent.width; height: keyBadge.height
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "#" + (ranking.index + 1)
                                color: root.mutedColor
                                font.pixelSize: Theme.fontSizeSmall
                            }
                            Rectangle {
                                id: keyBadge
                                anchors.right: parent.right
                                width: Math.min(parent.width * 0.72, keyName.implicitWidth + Theme.spacingS * 2)
                                height: keyName.implicitHeight + Theme.spacingXS
                                radius: 5
                                color: Theme.withAlpha(Theme.surfaceText, 0.12)
                                StyledText {
                                    id: keyName
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.spacingXS
                                    anchors.rightMargin: Theme.spacingXS
                                    text: ranking.modelData.legend
                                    font.pixelSize: Theme.fontSizeSmall
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }
                        StyledText {
                            id: countLabel
                            width: parent.width
                            text: Number(ranking.modelData.count).toLocaleString(Qt.locale(), "f", 0)
                            font.pixelSize: Theme.fontSizeLarge + 4
                            font.weight: Theme.fontWeightMedium
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: Theme.fontSizeSmall
                            color: root.contentColor
                        }
                        Rectangle {
                            width: parent.width
                            height: 4
                            radius: 2
                            color: Theme.withAlpha(Theme.surfaceText, 0.12)
                            Rectangle {
                                width: parent.width * ranking.modelData.count / root.peak
                                height: parent.height
                                radius: parent.radius
                                color: root.accentColor
                            }
                        }
                    }
                }
            }
        }
        Rectangle {
            width: parent.width; height: Theme.outlineWidth
            color: Theme.withAlpha(Theme.outline, 0.30)
        }
        DButton {
            objectName: "digitalActivityKeyboardExtras"
            width: parent.width
            variant: "text"
            iconName: root.extrasExpanded ? "expand_less" : "expand_more"
            text: I18n.trFor("wellbeingInsights", "Media & other keys")
            buttonHeight: Theme.buttonHeightXS
            Accessible.description: root.extrasExpanded ? I18n.trFor("wellbeingInsights", "Expanded") : I18n.trFor("wellbeingInsights", "Collapsed")
            onClicked: root.extrasExpanded = !root.extrasExpanded
        }
        Flow {
            id: extraFlow
            width: parent.width
            visible: root.extrasExpanded
            spacing: Theme.spacingXS
            Repeater {
                id: extraKeys
                model: root.extrasExpanded ? root.extras : []
                KeyboardKey {
                    required property int index
                    required property var modelData
                    code: modelData[0]
                    legend: modelData[1]
                    iconName: root.mediaIcons[code] ?? ""
                    width: Math.min(extraFlow.width, Math.max(46, labelWidth + (iconName ? 20 : 0) + 16))
                    peak: root.peak
                    count: root.observed ? (root.counts[code] ?? 0) : null
                    selected: root.selectedCode === code
                    onActivated: root.selectedCode = root.selectedCode === code ? 0 : code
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
