// Compares displays by the selected metric using proportional DMS accent bars and readable totals.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DCard {
    id: root
    objectName: "digitalActivityScreenDistribution"
    property var rows: []
    property var metrics: []
    property string selected: ""
    property var formatValue
    signal metricRequested(string id)
    readonly property real total: rows.reduce((sum, row) => sum + (row.value ?? 0), 0)
    visible: rows.length > 0
    implicitHeight: body.implicitHeight + pad * 2
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    readonly property var ranked: rows.slice().sort((a, b) => (b.value ?? -1) - (a.value ?? -1))

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingM
        Flow {
            id: distributionHeader
            width: parent.width
            spacing: Theme.spacingS
            Column {
                width: distributionHeader.width >= 490 ? distributionHeader.width - distributionMetric.width - distributionHeader.spacing : distributionHeader.width
                spacing: Theme.spacingXS
                StyledText {
                    width: parent.width
                    text: root.tr("Screen usage distribution")
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
                StyledText {
                    width: parent.width
                    text: root.tr("%1 by screen").arg(root.tr(root.metrics.find(item => item.id === root.selected)?.label ?? "Activity"))
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    elide: Text.ElideRight
                }
            }
            DDropdown {
                id: distributionMetric
                width: Math.min(170, distributionHeader.width)
                dropdownWidth: width
                text: ""
                focusPolicy: Qt.StrongFocus
                optionValues: root.metrics.map(item => item.id)
                options: root.metrics.map(item => root.tr(item.label))
                currentValue: root.selected
                onValueChanged: id => root.metricRequested(id)
            }
        }

        Repeater {
            model: root.ranked
            Column {
                id: row
                required property var modelData
                required property int index
                readonly property real fraction: root.total > 0 ? (modelData.value ?? 0) / root.total : 0
                width: body.width
                spacing: Theme.spacingXS
                Row {
                    width: parent.width
                    spacing: Theme.spacingS
                    Rectangle {
                        id: rank
                        width: 24; height: 24; radius: 6
                        color: Theme.withAlpha(Theme.surfaceText, 0.09)
                        StyledText { anchors.centerIn: parent; text: Number(row.index + 1).toLocaleString(Qt.locale()); font.pixelSize: Theme.fontSizeSmall }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - rank.width - amount.width - 2 * parent.spacing)
                        textFormat: Text.PlainText
                        text: row.modelData.name + (row.modelData.connector ? " · " + row.modelData.connector : "")
                        elide: Text.ElideRight
                    }
                    StyledText {
                        id: amount
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width * 0.52)
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: root.formatValue(row.modelData.value)
                            + (row.modelData.value != null && root.total > 0 ? "  ·  " + Math.round(row.fraction * 100) + "%" : "")
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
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
                        color: Theme.withAlpha(Theme.surfaceText, 0.84)
                    }
                }
            }
        }
    }
}
