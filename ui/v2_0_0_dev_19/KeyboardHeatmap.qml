// The physical keyboard as a map of use, with the ten busiest keys beside or below it. One line reads whichever key
// is under the pointer or the arrow keys, so a hundred keys need no tooltips. Depends on KeyboardLayout.js.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "KeyboardLayout.js" as Layout

Column {
    id: root
    objectName: "digitalActivityHeatmap"
    property var counts: ({})
    property bool observed: false
    property bool repeats: false
    property int markedCode: 0
    readonly property real total: Object.values(counts).reduce((sum, value) => sum + Number(value), 0)
    readonly property real peak: Math.max(1, ...Object.values(counts))
    // Media and unusual keys appear only once they were used.
    readonly property var extras: Layout.extras(counts).filter(key => (counts[key[0]] ?? 0) > 0)
    readonly property var legends: {
        const found = {};
        for (const row of Layout.rows) for (const cell of row) if (cell[0]) found[cell[0]] = cell[1];
        for (const key of extras) found[key[0]] = key[1];
        return found;
    }
    readonly property var topKeys: observed ? Object.entries(counts).filter(([code, count]) => Number(count) > 0 && legends[code])
        .sort((a, b) => Number(b[1]) - Number(a[1])).slice(0, 10).map(([code, count]) => ({code: Number(code), legend: legends[code], count: Number(count)})) : []
    spacing: Theme.spacingM
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function number(value) { return Number(value).toLocaleString(Qt.locale(), "f", 0); }
    function reading(code) {
        const count = counts[code] ?? 0;
        return legends[code] + "   " + number(count) + (total > 0 ? "   " + (count / total * 100).toLocaleString(Qt.locale(), "f", 1) + "%" : "");
    }

    SectionTitle {
        width: parent.width
        title: root.tr("Keys")
        Caption {
            objectName: "digitalActivityKeyReading"
            anchors.verticalCenter: parent.verticalCenter
            visible: root.markedCode > 0
            text: root.markedCode > 0 ? root.reading(root.markedCode) : ""
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeSmall + 1
            font.features: ({tnum: 1})
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.markedCode === 0
            spacing: Theme.spacingXS
            Caption { anchors.verticalCenter: parent.verticalCenter; text: root.tr("Less") }
            Repeater {
                model: 5
                Rectangle { required property int index; anchors.verticalCenter: parent.verticalCenter; width: 11; height: 11; radius: 3; color: Qt.tint(Theme.surface, Theme.withAlpha(Theme.surfaceText, 0.05 + index / 4 * 0.85)) }
            }
            Caption { anchors.verticalCenter: parent.verticalCenter; text: root.tr("More") }
        }
    }

    FocusScope {
        id: board
        width: parent.width
        // The full-size layout is 23.75 units wide; keys shrink with the page rather than scroll.
        readonly property real unit: width / 23.75
        readonly property real rowHeight: Math.max(16, Math.min(36, unit))
        readonly property real gap: Math.max(1, Math.min(3, unit * 0.08))
        height: rowHeight * Layout.rows.length + rowHeight * 0.35
        activeFocusOnTab: root.observed
        Accessible.role: Accessible.Chart
        Accessible.name: root.markedCode > 0 ? root.reading(root.markedCode) : root.tr("Keyboard heatmap")
        onActiveFocusChanged: if (!activeFocus) root.markedCode = 0
        // {code, legend, x, y, width} in units, measured once; everything below reads this list.
        readonly property var keys: {
            const list = [];
            Layout.rows.forEach((row, line) => {
                let x = 0;
                for (const [code, legend, span] of row) {
                    if (code) list.push({code: code, legend: legend, x: x, line: line, span: span ?? 1});
                    x += span ?? 1;
                }
            });
            return list;
        }
        function step(horizontal, vertical) {
            const now = keys.find(key => key.code === root.markedCode) ?? keys.find(key => key.code === 57);
            if (root.markedCode === 0) { root.markedCode = now.code; return; }
            const center = now.x + now.span / 2;
            const row = keys.filter(key => key.line === now.line + vertical);
            const next = horizontal ? row[row.indexOf(now) + horizontal] : row.reduce((best, key) => !best || Math.abs(key.x + key.span / 2 - center) < Math.abs(best.x + best.span / 2 - center) ? key : best, null);
            if (next) root.markedCode = next.code;
        }
        Keys.onLeftPressed: step(-1, 0)
        Keys.onRightPressed: step(1, 0)
        Keys.onUpPressed: step(0, -1)
        Keys.onDownPressed: step(0, 1)

        Repeater {
            model: board.keys
            KeyboardKey {
                required property var modelData
                x: modelData.x * board.unit + board.gap / 2
                // The function row stands apart, as it does on the desk.
                y: modelData.line * board.rowHeight + (modelData.line > 0 ? board.rowHeight * 0.35 : 0) + board.gap / 2
                width: modelData.span * board.unit - board.gap
                height: board.rowHeight - board.gap
                legend: modelData.legend
                count: root.observed ? root.counts[modelData.code] ?? 0 : null
                peak: root.peak
                marked: root.markedCode === modelData.code
            }
        }
        FocusRing { visible: board.activeFocus && root.markedCode === 0; radius: Theme.cornerRadius / 2 }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            function find(x, y) {
                const line = y < board.rowHeight ? 0 : Math.floor((y - board.rowHeight * 0.35) / board.rowHeight), units = x / board.unit;
                return board.keys.find(key => key.line === line && units >= key.x && units < key.x + key.span)?.code ?? 0;
            }
            onPositionChanged: mouse => root.markedCode = find(mouse.x, mouse.y)
            onExited: root.markedCode = 0
        }
    }

    Flow {
        objectName: "digitalActivityKeyboardExtras"
        width: parent.width
        visible: root.extras.length > 0
        spacing: Theme.spacingXS
        Repeater {
            model: root.extras
            KeyboardKey {
                required property var modelData
                width: Math.max(Theme.fontSizeMedium * 3, modelData[1].length * Theme.fontSizeSmall * 0.62 + Theme.spacingM)
                height: board.rowHeight
                legend: modelData[1]
                count: root.counts[modelData[0]]
                peak: root.peak
                marked: root.markedCode === modelData[0]
                HoverHandler { onHoveredChanged: root.markedCode = hovered ? parent.modelData[0] : 0 }
            }
        }
    }

    // ===== Busiest keys =====
    Grid {
        id: ranking
        objectName: "digitalActivityKeyboardRankings"
        width: parent.width
        visible: root.topKeys.length > 0
        topPadding: Theme.spacingS
        columns: width >= Theme.fontSizeMedium * 40 ? 2 : 1
        columnSpacing: Theme.spacingXL * 2
        readonly property int lines: Math.ceil(root.topKeys.length / columns)
        Repeater {
            model: root.topKeys.length
            Item {
                id: line
                required property int index
                // The order runs down the first column, then down the second.
                readonly property var key: root.topKeys[index % ranking.columns * ranking.lines + Math.floor(index / ranking.columns)] ?? ({code: 0, legend: "", count: 0})
                width: (ranking.width - (ranking.columns - 1) * ranking.columnSpacing) / ranking.columns
                height: Theme.fontSizeMedium * 2.3
                HoverHandler { onHoveredChanged: root.markedCode = hovered ? line.key.code : 0 }
                Rectangle {
                    id: cap
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(height, legend.implicitWidth + Theme.spacingS * 2)
                    height: Theme.fontSizeMedium * 1.7
                    radius: Theme.cornerRadius / 3
                    color: Theme.withAlpha(Theme.surfaceText, root.markedCode === line.key.code ? 0.2 : Ink.raised)
                    StyledText { id: legend; anchors.centerIn: parent; text: line.key.legend; font.pixelSize: Theme.fontSizeSmall; font.weight: Theme.fontWeightMedium; wrapMode: Text.NoWrap }
                }
                Rectangle {
                    id: track
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.fontSizeMedium * 7
                    anchors.right: count.left
                    anchors.rightMargin: Theme.spacingM
                    anchors.verticalCenter: parent.verticalCenter
                    height: 4
                    radius: 2
                    color: Theme.withAlpha(Theme.surfaceText, Ink.raised)
                    Rectangle { anchors.left: parent.left; width: parent.width * line.key.count / root.peak; height: 4; radius: 2; color: Theme.withAlpha(Theme.surfaceText, 0.88); Behavior on width { enabled: !DCommon.Style.reduceMotion; Settle {} } }
                }
                StyledText {
                    id: count
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.fontSizeMedium * 4
                    horizontalAlignment: Text.AlignRight
                    text: root.number(line.key.count)
                    font.features: ({tnum: 1})
                    wrapMode: Text.NoWrap
                }
            }
        }
    }
}
