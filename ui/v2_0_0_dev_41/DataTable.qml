// Aligned figures: one flexible name column, then fixed right-aligned columns that leave by priority when space is
// short, so a figure never wraps. A header click sorts by that column. Rows may open something, carry one action, and
// explain a caveat behind one icon. Row objects keep their delegates, so a new report changes figures in place.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Tone.js" as Tone

Column {
    id: root
    // {label, width (in text sizes), priority (lower stays longer), align: "left" for words, sortable: false to opt out}
    property var columns: []
    // {id, cells: [name, …], icon? | logo? | app?, live?, muted?, tag?, bar? (0..1), note?, noteIcon?, action?: {icon, tip}, objectName?}
    // A cell is text or {text, value, dim?} or {delta, exact}; value is what sorting compares.
    property var rows: []
    property var total: null
    property bool opens: false
    property int sortColumn: -1
    property bool descending: true
    property int limit: 0
    // Off for the later tables of a series that share the first one's columns.
    property bool headed: true
    property string headName: ""
    // Before the first answer, quiet lines hold the place of the rows, under the header they will have.
    property bool loading: false
    readonly property bool waiting: loading && rows.length === 0
    property int placeholders: 4
    signal rowClicked(var row)
    signal actionClicked(var row)
    readonly property real unit: Theme.fontSizeMedium
    ChangeRoom { id: changes }
    readonly property bool hasActions: rows.some(row => !!row.action)
    readonly property real trailing: hasActions ? Theme.buttonHeightXS + Theme.spacingXS : opens ? Theme.iconSizeSmall + Theme.spacingXS : 0
    readonly property real gutter: Theme.spacingL
    // What the names need, in text sizes: the least important column leaves before a usual name is cut. Very long names give way.
    readonly property real nameRoom: Math.max(9, Math.min(11.5, Math.max(0, ...rows.map(row => String(row.cells[0]?.text ?? row.cells[0] ?? "").length)) * 0.52 + 2.6)) + (rows.some(row => !!row.note) ? 2 : 0)
    // Width of each column in text sizes; one with changes grows with its longest figure.
    readonly property var spans: columns.map((column, index) => rows.some(row => row.cells[index]?.delta !== undefined) ? changes.of(rows.map(row => row.cells[index]?.delta), column.width) : column.width ?? 6)
    readonly property var shown: {
        const keep = columns.map((column, index) => index === 0);
        let room = width - unit * nameRoom - trailing;
        // A column of changes without a single one to show gives its place to the others.
        const silent = index => rows.length > 0 && rows.every(row => row.cells[index] !== null && typeof row.cells[index] === "object" && row.cells[index].delta === null);
        for (const index of columns.map((column, index) => index).slice(1).sort((a, b) => (columns[a].priority ?? 0) - (columns[b].priority ?? 0))) {
            if (silent(index)) continue;
            const need = spans[index] * unit + gutter;
            if (need > room) break;
            room -= need;
            keep[index] = true;
        }
        return keep;
    }
    readonly property var ordered: {
        if (sortColumn < 0 || sortColumn >= columns.length) return rows;
        const key = row => { const cell = row.cells[sortColumn]; return typeof cell === "object" && cell !== null ? cell.value ?? cell.delta?.percent ?? null : cell; };
        const sorted = rows.slice().sort((a, b) => {
            const first = key(a), second = key(b);
            if (first === second) return 0;
            if (first === null || first === undefined) return 1;
            if (second === null || second === undefined) return -1;
            const order = typeof first === "string" ? String(first).localeCompare(String(second)) : first - second;
            return descending ? -order : order;
        });
        return sorted;
    }
    readonly property var visibleRows: limit > 0 ? ordered.slice(0, limit) : ordered
    function sortBy(index) {
        if (sortColumn === index) { descending = !descending; return; }
        sortColumn = index;
        // Names read best from A, figures from the largest.
        descending = index > 0;
    }

    component Cell: Item {
        id: cell
        required property int column
        property var content: ""
        property bool muted: false
        property bool strong: false
        readonly property bool plain: typeof content !== "object" || content === null
        readonly property bool compares: !plain && content.delta !== undefined
        readonly property string text: plain ? content ?? "" : compares ? "—" : content.text ?? ""
        readonly property bool wordy: root.columns[column]?.align === "left"
        visible: root.shown[column] ?? false
        width: visible ? root.spans[column] * root.unit + root.gutter : 0
        height: parent?.height ?? 0
        StyledText {
            visible: !cell.compares || !difference.visible
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            width: parent.width - root.gutter
            horizontalAlignment: cell.wordy ? Text.AlignLeft : Text.AlignRight
            text: cell.text
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            font.features: ({tnum: 1})
            font.weight: cell.strong ? Theme.fontWeightMedium : Theme.fontWeight
            color: Theme.withAlpha(Theme.surfaceText, cell.muted || cell.text === "—" || !cell.plain && cell.content.dim ? Ink.secondary : 1)
        }
        Change { id: difference; visible: (known || fresh) && cell.compares; namesNew: true; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; delta: cell.compares ? cell.content.delta : null; exact: cell.compares ? cell.content.exact ?? "" : ""; pixelSize: Theme.fontSizeSmall + 1; focusPolicy: Qt.NoFocus }
    }

    // ===== Header =====
    Item {
        objectName: root.headName
        width: root.width
        height: root.unit * 2
        visible: root.headed && (root.rows.length > 0 || root.waiting)
        component Head: Item {
            id: head
            required property int column
            readonly property bool sorted: root.sortColumn === column
            readonly property bool sortable: root.columns[column]?.sortable !== false && root.rows.length > 1
            readonly property bool wordy: column === 0 || root.columns[column]?.align === "left"
            height: parent?.height ?? 0
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: head.wordy ? parent.left : undefined
                anchors.leftMargin: head.column === 0 ? 0 : root.gutter
                anchors.right: head.wordy ? undefined : parent.right
                spacing: 2
                layoutDirection: head.wordy ? Qt.LeftToRight : Qt.RightToLeft
                Caption { text: root.columns[head.column]?.label ?? ""; color: Theme.withAlpha(Theme.surfaceText, head.sorted || headPointer.containsMouse && head.sortable ? 1 : Ink.secondary) }
                DIcon { anchors.verticalCenter: parent.verticalCenter; visible: head.sorted; name: root.descending ? "arrow_drop_down" : "arrow_drop_up"; size: Theme.iconSizeSmall; color: Theme.surfaceText }
            }
            MouseArea { id: headPointer; anchors.fill: parent; enabled: head.sortable; hoverEnabled: true; cursorShape: head.sortable ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: root.sortBy(head.column) }
            Accessible.role: Accessible.ColumnHeader
            Accessible.name: root.columns[column]?.label ?? ""
            Accessible.onPressAction: if (sortable) root.sortBy(column)
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: root.trailing
            height: parent.height
            Repeater {
                model: Math.max(0, root.columns.length - 1)
                Head { required property int index; column: index + 1; visible: root.shown[column] ?? false; width: visible ? root.spans[column] * root.unit + root.gutter : 0 }
            }
        }
        Head { column: 0; anchors.left: parent.left; width: root.unit * 8 }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line) }
    }

    // ===== First load =====
    Repeater {
        model: root.waiting ? root.placeholders : 0
        Item {
            required property int index
            width: root.width
            height: root.unit * 2.75
            Rectangle { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; width: root.unit * (11 - parent.index % 3 * 2); height: root.unit * 0.8; radius: 4; color: Theme.withAlpha(Theme.surfaceText, Ink.raised) }
            Rectangle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: root.unit * 4; height: root.unit * 0.8; radius: 4; color: Theme.withAlpha(Theme.surfaceText, Ink.raised) }
        }
    }

    // ===== Rows =====
    Repeater {
        model: root.visibleRows.length
        FocusScope {
            id: line
            required property int index
            readonly property var row: root.visibleRows[index] ?? ({cells: []})
            readonly property var cells: row.cells
            readonly property string label: typeof cells[0] === "object" ? cells[0]?.text ?? "" : cells[0] ?? ""
            readonly property bool lit: root.opens && (pointer.containsMouse || activeFocus)
            objectName: row.objectName ?? ""
            width: root.width
            height: root.unit * 2.75
            activeFocusOnTab: root.opens
            Accessible.role: root.opens ? Accessible.Button : Accessible.Row
            Accessible.name: cells.map(cell => typeof cell === "object" && cell !== null ? cell.text ?? "" : cell).filter(text => text).join(", ")
            Accessible.onPressAction: open()
            function open() { if (root.opens) root.rowClicked(row); }
            function clicked() { open(); }
            Keys.onReturnPressed: open()
            Keys.onSpacePressed: open()

            Rectangle {
                x: -Theme.spacingS
                width: parent.width + Theme.spacingS * 2
                height: parent.height
                radius: Theme.cornerRadius / 2
                color: Theme.withAlpha(Theme.surfaceText, pointer.pressed && root.opens ? 0.1 : line.lit ? Ink.hover : 0)
                FocusRing { visible: line.activeFocus && !pointer.containsMouse && root.opens }
            }
            MouseArea { id: pointer; anchors.fill: parent; hoverEnabled: true; enabled: root.opens; cursorShape: Qt.PointingHandCursor; onClicked: line.open() }
            Row {
                id: figures
                anchors.right: parent.right
                anchors.rightMargin: root.trailing
                height: parent.height
                Repeater {
                    model: Math.max(0, root.columns.length - 1)
                    Cell { required property int index; column: index + 1; content: line.cells[column] ?? ""; muted: line.row.muted ?? false }
                }
            }
            Row {
                id: lead
                // What the figures leave to the name and its bar.
                readonly property real free: line.width - figures.width - root.trailing
                anchors.left: parent.left
                height: parent.height
                width: Math.max(0, free - (track.visible ? track.width : 0))
                spacing: Theme.spacingS + 2
                Item {
                    id: mark
                    readonly property bool used: !!line.row.app || !!line.row.logo || !!line.row.icon
                    visible: used
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.iconSizeMedium
                    height: Theme.iconSizeMedium
                    Loader { anchors.fill: parent; active: !!line.row.app; sourceComponent: ArchivedAppIcon { app: line.row.app; iconSize: Theme.iconSizeMedium } }
                    Image { anchors.centerIn: parent; width: Theme.iconSizeSmall + 2; height: width; visible: !!line.row.logo; source: line.row.logo ?? ""; sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectFit; opacity: line.row.muted ? 0.6 : 1 }
                    DIcon { anchors.centerIn: parent; visible: !line.row.app && !line.row.logo && !!line.row.icon; name: line.row.icon ?? ""; size: Theme.iconSizeSmall + 2; color: Theme.withAlpha(Theme.surfaceText, line.row.muted ? Ink.secondary : 0.85) }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property real room: lead.width - (mark.visible ? mark.width + lead.spacing : 0) - (tag.visible ? tag.width + lead.spacing : 0) - (dot.visible ? dot.width + lead.spacing : 0) - (hint.visible ? hint.width + lead.spacing : 0)
                    width: Math.min(implicitWidth, Math.max(0, room))
                    // A name in another script must not flip to the far side of its column.
                    horizontalAlignment: Text.AlignLeft
                    text: line.label
                    textFormat: Text.PlainText
                    wrapMode: Text.NoWrap
                    color: Theme.withAlpha(Theme.surfaceText, line.row.muted ? Ink.secondary : 1)
                }
                Rectangle { id: dot; visible: line.row.live === true; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 4; color: Tone.decrease(Theme) }
                Rectangle {
                    id: tag
                    visible: (line.row.tag ?? "") !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    width: tagText.implicitWidth + Theme.spacingS * 2
                    height: tagText.implicitHeight + 4
                    radius: height / 2
                    color: Theme.withAlpha(Theme.surfaceText, 0.1)
                    Caption { id: tagText; anchors.centerIn: parent; text: line.row.tag ?? "" }
                }
                InfoHint { id: hint; objectName: line.row.noteName ?? ""; visible: (line.row.note ?? "") !== ""; anchors.verticalCenter: parent.verticalCenter; note: line.row.note ?? ""; iconName: line.row.noteIcon ?? "info" }
            }
            ShareBar {
                id: track
                // The bar is a reading aid; it goes before any name is cut.
                visible: line.row.bar !== undefined && lead.free > root.unit * 20
                anchors.right: figures.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(root.unit * 13, lead.free * 0.36)
                level: line.row.bar ?? 0
            }
            DIcon { visible: root.opens && !root.hasActions; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; name: I18n.isRtl ? "chevron_left" : "chevron_right"; size: Theme.iconSizeSmall; color: Theme.withAlpha(Theme.surfaceText, line.lit ? 1 : Ink.tertiary) }
            DActionButton { objectName: line.row.action?.objectName ?? ""; visible: !!line.row.action; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; iconName: line.row.action?.icon ?? ""; iconSize: Theme.iconSizeSmall + 2; iconColor: Theme.withAlpha(Theme.surfaceText, line.lit || hovered ? 1 : Ink.secondary); tooltipText: line.row.action?.tip ?? ""; onClicked: root.actionClicked(line.row) }
            Rectangle { visible: line.index < root.visibleRows.length - 1; anchors.bottom: parent.bottom; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line * 0.7) }
        }
    }

    // ===== Total =====
    Item {
        objectName: root.total?.objectName ?? ""
        readonly property var cells: root.total?.cells ?? []
        visible: root.total !== null && root.rows.length > 0
        width: root.width
        height: visible ? root.unit * 2.9 : 0
        Rectangle { width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.strongLine) }
        StyledText { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: root.total?.cells?.[0] ?? ""; font.weight: Theme.fontWeightMedium; wrapMode: Text.NoWrap }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: root.trailing
            height: parent.height
            Repeater {
                model: Math.max(0, root.columns.length - 1)
                Cell { required property int index; column: index + 1; strong: true; content: root.total?.cells?.[column] ?? "" }
            }
        }
    }
}
