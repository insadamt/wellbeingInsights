// Shared interface totals and live rate card for the list and the detail page.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "NetworkFormatDecimal.js" as Format
import "NetworkInterfaceLabels.js" as Labels

DCard {
    id: root
    required property var link
    required property string period
    objectName: "networkInterfaceCard"
    readonly property string status: I18n.trFor("wellbeingInsights", Labels.status(link.status))
    readonly property string kind: I18n.trFor("wellbeingInsights", Labels.kind(link.kind))
    color: Theme.surfaceContainerHigh
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: content.implicitHeight + pad * 2
    Accessible.name: link.name + ", " + status + ", " + kind + ", " + Format.pair(link.rx, link.tx)
    Accessible.role: clickable ? Accessible.Button : Accessible.Pane
    Column {
        id: content
        width: parent.width
        spacing: Theme.spacingM
        RowLayout {
            width: parent.width
            spacing: Theme.spacingM
            Rectangle {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                radius: Math.min(Theme.cornerRadius, 11)
                color: Theme.withAlpha(Theme.surfaceText, 0.10)
                DIcon {
                    anchors.centerIn: parent
                    size: Theme.iconSizeMedium
                    name: root.link.kind === "wifi" ? "wifi" : "settings_ethernet"
                    color: Theme.surfaceText
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Theme.spacingXS
                StyledText {
                    Layout.fillWidth: true
                    text: root.link.name
                    elide: Text.ElideRight
                    font.weight: Theme.fontWeightMedium
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignLeft
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXS
                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: root.link.status === "up" ? Theme.surfaceText : Theme.surfaceVariantText
                        opacity: root.link.status === "up" ? 1 : 0.52
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.status + " · " + root.kind
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.surfaceVariantText
                        elide: Text.ElideRight
                    }
                }
            }
            DIcon {
                visible: root.clickable
                name: I18n.isRtl ? "chevron_left" : "chevron_right"
                size: Theme.iconSizeSmall
                color: Theme.surfaceVariantText
            }
        }
        Rectangle { width: parent.width; height: Theme.outlineWidth; color: root.border.color }
        Row {
            id: metrics
            width: parent.width
            spacing: Theme.spacingM
            Repeater {
                model: [ {title: "↓  " + I18n.trFor("wellbeingInsights", "Received"), amount: root.link.rx, rate: root.link.rate?.[0], delta: root.link.delta_rx},
                         {title: "↑  " + I18n.trFor("wellbeingInsights", "Sent"), amount: root.link.tx, rate: root.link.rate?.[1], delta: root.link.delta_tx} ]
                Column {
                    id: metric
                    required property var modelData
                    width: (metrics.width - metrics.spacing) / 2
                    spacing: Theme.spacingS
                    StyledText { width: parent.width; text: parent.modelData.title; color: Theme.surfaceVariantText; elide: Text.ElideRight }
                    StyledText {
                        width: parent.width
                        text: Format.bytes(parent.modelData.amount)
                        font.pixelSize: Theme.fontSizeDisplay
                        minimumPixelSize: Theme.fontSizeMedium
                        fontSizeMode: Text.HorizontalFit
                        elide: Text.ElideRight
                    }
                    DeltaBadge {
                        width: Math.min(singleLineWidth, metric.width)
                        visible: root.period !== "all" && metric.modelData.amount != null
                        delta: metric.modelData.delta ?? null
                        changeText: Format.change(delta)
                        period: root.period
                        missingComparisonText: I18n.trFor("wellbeingInsights", "No baseline")
                        increaseColor: Theme.primary
                        decreaseColor: Theme.primary
                    }
                    StyledText { width: parent.width; visible: parent.modelData.rate != null; text: Format.bytes(parent.modelData.rate, true); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight }
                }
            }
        }
    }
}
