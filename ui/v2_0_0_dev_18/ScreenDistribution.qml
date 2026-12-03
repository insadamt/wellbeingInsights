// Compares displays by the selected metric using proportional DMS accent bars and readable totals.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DCard {
    id: root
    property var rows: []
    property var metrics: []
    property string selected: ""
    property var formatValue
    signal metricRequested(string id)
    readonly property real total: rows.reduce((sum, row) => sum + (row.value ?? 0), 0)
    visible: rows.length > 0
    implicitHeight: body.height + pad * 2

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingM
        StyledText { text: root.tr("Screen usage distribution"); font.weight: Theme.fontWeightMedium }
        DDropdown {
            width: parent.width
            text: root.tr("Distribution metric")
            focusPolicy: Qt.StrongFocus
            optionValues: root.metrics.map(item => item.id)
            options: root.metrics.map(item => root.tr(item.label))
            currentValue: root.selected
            onValueChanged: id => root.metricRequested(id)
        }

        Repeater {
            model: root.rows
            Column {
                id: row
                required property var modelData
                readonly property real fraction: root.total > 0 ? (modelData.value ?? 0) / root.total : 0
                width: body.width
                spacing: Theme.spacingXS
                Row {
                    width: parent.width
                    spacing: Theme.spacingS
                    StyledText {
                        width: Math.max(0, parent.width - amount.width - parent.spacing)
                        textFormat: Text.PlainText
                        text: row.modelData.name + (row.modelData.connector ? " · " + row.modelData.connector : "")
                        elide: Text.ElideRight
                    }
                    StyledText {
                        id: amount
                        text: root.formatValue(row.modelData.value)
                            + (row.modelData.value != null && root.total > 0 ? "  ·  " + Math.round(row.fraction * 100) + "%" : "")
                        color: Theme.surfaceVariantText
                    }
                }
                Rectangle {
                    width: parent.width
                    height: 5
                    radius: height / 2
                    color: Theme.surfaceContainerHighest
                    Rectangle {
                        width: parent.width * row.fraction
                        height: parent.height
                        radius: parent.radius
                        color: Theme.primary
                    }
                }
            }
        }
    }
}
