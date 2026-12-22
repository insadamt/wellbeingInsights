// Aligned breakdown rows: a title header with column labels, right-aligned tabular figures, an optional
// bold total row, and columns that drop by priority when narrow so a cell never wraps. Rows may open
// on click and carry one trailing action; caveats live in a hover flag beside the row label, not in prose.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property string title: ""
    // Notes behind the info icon beside the title, one per line.
    property var notes: []
    // {label, width (in font-size units), priority (lower stays longer), align: "left" for text}
    property var columns: []
    // {cells, icon?, shade?, muted?, tag?, tones?: {column: "increase"|"decrease"}, flag?: {icon, tip, objectName},
    //  objectName?, action?: {icon, text, tip, enabled, objectName}}
    property var rows: []
    property var total: null
    property bool rowsClickable: false
    // Optional {icon, tip, objectName, enabled}: an icon button at the end of the header, such as "add".
    property var headerAction: null
    property real trailingWidth: rowsClickable ? Theme.iconSizeSmall + Theme.spacingS : 0
    signal rowClicked(var row)
    signal headerActionClicked()
    signal actionClicked(var row)
    readonly property real unit: Theme.fontSizeMedium
    // Same change colours as DeltaBadge: green for less, red for more.
    readonly property bool darkSurface: (Theme.surfaceContainerHigh.r * 0.299 + Theme.surfaceContainerHigh.g * 0.587 + Theme.surfaceContainerHigh.b * 0.114) < 0.5
    readonly property color decreaseColor: darkSurface ? "#66BB6A" : "#1B7A37"
    readonly property real leadMinimum: unit * 8
    // Keeps the most important columns, in priority order, that fit beside the label column.
    readonly property var shown: {
        const order = columns.map((column, index) => index).slice(1)
            .sort((a, b) => (columns[a].priority ?? 0) - (columns[b].priority ?? 0));
        const keep = [0];
        let room = width - leadMinimum - trailingWidth - Theme.spacingS * 2;
        for (const index of order) {
            const need = (columns[index].width ?? 6) * unit + Theme.spacingS;
            if (need > room) break;
            room -= need;
            keep.push(index);
        }
        return columns.map((column, index) => keep.includes(index));
    }
    spacing: 0

    DTooltipV2 { id: tooltip }

    component Hint: Item {
        id: hint
        property string iconName: "info"
        property string tip: ""
        implicitWidth: Theme.iconSizeSmall
        implicitHeight: Theme.iconSizeSmall
        DIcon { anchors.centerIn: parent; name: hint.iconName; size: Theme.iconSizeSmall - 2; color: Theme.withAlpha(Theme.surfaceText, 0.62) }
        HoverHandler {
            onHoveredChanged: hovered ? tooltip.show(hint.tip, hint, 0, 0, "top") : tooltip.hide()
        }
        Accessible.role: Accessible.StaticText
        Accessible.name: tip
    }

    component Cell: StyledText {
        required property int column
        Layout.preferredWidth: (root.columns[column].width ?? 6) * root.unit
        Layout.minimumWidth: Layout.preferredWidth
        Layout.maximumWidth: Layout.preferredWidth
        // A gutter before every figure column keeps neighbouring values from touching.
        Layout.leftMargin: Theme.spacingS
        visible: root.shown[column] ?? false
        horizontalAlignment: root.columns[column].align === "left" ? Text.AlignLeft : Text.AlignRight
        font.features: ({tnum: 1})
        elide: Text.ElideRight
        wrapMode: Text.NoWrap
        maximumLineCount: 1
        textFormat: Text.PlainText
    }

    // ===== Header =====
    RowLayout {
        width: root.width
        height: root.unit * 2.2
        spacing: 0
        Item { implicitWidth: Theme.spacingS }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Theme.spacingXS
            StyledText {
                Layout.minimumWidth: 0
                text: root.title !== "" ? root.title : (root.columns[0]?.label ?? "")
                color: root.title !== "" ? Theme.surfaceText : Theme.withAlpha(Theme.surfaceText, 0.62)
                // Size, not weight, sets the title apart: the configured font may lack its bold faces.
                font.pixelSize: root.title !== "" ? Theme.fontSizeLarge : Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            Hint {
                objectName: "digitalActivityTableNotes"
                visible: root.notes.length > 0
                tip: root.notes.join("\n")
            }
            Item { Layout.fillWidth: true }
        }
        Repeater {
            model: root.columns.length - 1
            Cell {
                required property int index
                column: index + 1
                // An empty table shows only its title and add action, never bare column labels.
                text: root.rows.length > 0 ? root.columns[column].label : ""
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                font.pixelSize: Theme.fontSizeSmall
            }
        }
        Item {
            implicitWidth: root.trailingWidth + Theme.spacingS
            Layout.fillHeight: true
            DActionButton {
                objectName: root.headerAction?.objectName ?? ""
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: root.headerAction !== null
                iconName: root.headerAction?.icon ?? "add"
                tooltipText: root.headerAction?.tip ?? ""
                Accessible.name: tooltipText
                enabled: root.headerAction?.enabled ?? true
                onClicked: root.headerActionClicked()
            }
        }
    }

    // ===== Rows =====
    Repeater {
        model: root.rows
        Item {
            id: line
            required property var modelData
            required property int index
            readonly property var cells: modelData.cells
            readonly property string details: modelData.details ?? ""
            objectName: modelData.objectName ?? ""
            width: root.width
            height: root.unit * 2.6
            activeFocusOnTab: root.rowsClickable
            Accessible.role: root.rowsClickable ? Accessible.Button : Accessible.Row
            Accessible.name: modelData.cells.join(", ")
            signal clicked()
            onClicked: root.rowClicked(modelData)
            Keys.onReturnPressed: clicked()
            Keys.onSpacePressed: clicked()

            Rectangle {
                width: parent.width
                height: Theme.outlineWidth
                color: Theme.withAlpha(Theme.outline, 0.16)
            }
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: Theme.outlineWidth
                radius: Theme.cornerRadius / 2
                visible: root.rowsClickable && (rowMouse.containsMouse || line.activeFocus)
                color: Theme.withAlpha(Theme.surfaceText, 0.06)
            }
            MouseArea {
                id: rowMouse
                anchors.fill: parent
                enabled: root.rowsClickable
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: line.clicked()
            }
            RowLayout {
                anchors.fill: parent
                spacing: 0
                Item { implicitWidth: Theme.spacingS }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Theme.spacingS
                    Image {
                        visible: (line.modelData.logo ?? "") !== ""
                        source: line.modelData.logo ?? ""
                        Layout.preferredWidth: Theme.iconSizeSmall
                        Layout.preferredHeight: Theme.iconSizeSmall
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 64
                        sourceSize.height: 64
                        Accessible.ignored: true
                    }
                    DIcon {
                        visible: (line.modelData.logo ?? "") === "" && (line.modelData.icon ?? "") !== ""
                        name: line.modelData.icon ?? ""
                        size: Theme.iconSizeSmall
                        color: line.modelData.muted ? Theme.withAlpha(Theme.surfaceText, 0.62) : Theme.surfaceText
                    }
                    Rectangle {
                        visible: line.modelData.shade !== undefined
                        implicitWidth: 8; implicitHeight: 8; radius: 4
                        color: Theme.withAlpha(Theme.surfaceText, line.modelData.shade ?? 1)
                    }
                    StyledText {
                        Layout.minimumWidth: 0
                        text: line.modelData.cells[0]
                        textFormat: Text.PlainText
                        color: line.modelData.muted ? Theme.withAlpha(Theme.surfaceText, 0.62) : Theme.surfaceText
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        visible: (line.modelData.tag ?? "") !== ""
                        implicitWidth: tagText.implicitWidth + Theme.spacingS * 2
                        implicitHeight: tagText.implicitHeight + 2
                        radius: height / 2
                        color: Theme.withAlpha(Theme.primary, 0.16)
                        StyledText { id: tagText; anchors.centerIn: parent; text: line.modelData.tag ?? ""; color: Theme.primary; font.pixelSize: Theme.fontSizeSmall }
                    }
                    Hint {
                        objectName: line.modelData.flag?.objectName ?? ""
                        visible: line.modelData.flag !== undefined
                        iconName: line.modelData.flag?.icon ?? "info"
                        tip: line.modelData.flag?.tip ?? ""
                    }
                    Item { Layout.fillWidth: true }
                }
                Repeater {
                    model: root.columns.length - 1
                    Cell {
                        required property int index
                        column: index + 1
                        readonly property string tone: line.modelData.tones?.[column] ?? ""
                        text: line.modelData.cells[column] ?? ""
                        color: tone === "increase" ? Theme.error : tone === "decrease" ? root.decreaseColor
                            : line.modelData.muted || text === "—" || text === "Not reported" ? Theme.withAlpha(Theme.surfaceText, 0.62) : Theme.surfaceText
                    }
                }
                Item {
                    implicitWidth: root.trailingWidth + Theme.spacingS
                    Layout.fillHeight: true
                    DIcon {
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.spacingXS
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.rowsClickable && line.modelData.action === undefined
                        name: "chevron_right"
                        size: Theme.iconSizeSmall
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    }
                    DActionButton {
                        objectName: line.modelData.action?.objectName ?? ""
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: line.modelData.action !== undefined && (line.modelData.action?.text ?? "") === ""
                        iconName: line.modelData.action?.icon ?? ""
                        tooltipText: line.modelData.action?.tip ?? ""
                        Accessible.name: tooltipText
                        enabled: line.modelData.action?.enabled ?? true
                        onClicked: root.actionClicked(line.modelData)
                    }
                    DButton {
                        objectName: line.modelData.action?.objectName ?? ""
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: (line.modelData.action?.text ?? "") !== ""
                        text: line.modelData.action?.text ?? ""
                        iconName: line.modelData.action?.icon ?? ""
                        variant: "tonal"
                        buttonHeight: Theme.buttonHeightXS
                        enabled: line.modelData.action?.enabled ?? true
                        onClicked: root.actionClicked(line.modelData)
                    }
                }
            }
        }
    }

    // ===== Total =====
    Item {
        objectName: root.total?.objectName ?? ""
        readonly property var cells: root.total?.cells ?? []
        visible: root.total !== null
        width: root.width
        height: root.unit * 2.6
        Rectangle { width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.outline, 0.4) }
        RowLayout {
            anchors.fill: parent
            spacing: 0
            Item { implicitWidth: Theme.spacingS }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.total?.cells?.[0] ?? ""
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            Repeater {
                model: root.columns.length - 1
                Cell {
                    required property int index
                    column: index + 1
                    text: root.total?.cells?.[column] ?? ""
                    font.weight: Theme.fontWeightMedium
                }
            }
            Item { implicitWidth: root.trailingWidth + Theme.spacingS }
        }
    }
}
