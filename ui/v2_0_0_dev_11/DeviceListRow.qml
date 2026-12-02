// Compact native device row for browsing, selecting, or disclosing connections and interfaces.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DButton {
    id: root
    property string label
    property string subtitle
    property string glyph: "devices_other"
    property string status
    property string trailingIcon: "chevron_right"
    property bool highlighted: false
    property bool flat: false
    readonly property bool dark: (Theme.surface.r * 0.299 + Theme.surface.g * 0.587 + Theme.surface.b * 0.114) < 0.5
    readonly property color statusInk: status === "connected" ? (dark ? "#9BCDAA" : "#23723D")
        : status === "unavailable" ? (dark ? "#D4BE8A" : "#745514") : Theme.surfaceVariantText
    readonly property string statusLabel: ({connected: I18n.trFor("wellbeingInsights", "Connected"),
        disconnected: I18n.trFor("wellbeingInsights", "Offline"),
        unavailable: I18n.trFor("wellbeingInsights", "Status unknown")})[status] ?? ""
    readonly property bool stacked: width < Theme.fontSizeMedium * 29
    buttonHeight: Math.max(42, rowContent.implicitHeight + 2 * Theme.spacingXS)
    radius: Math.min(8, Theme.cornerRadius)
    variant: "text"
    backgroundColor: flat ? "transparent" : Theme.withAlpha(highlighted ? Theme.primary : Theme.surfaceText, highlighted ? 0.11 : 0.04)
    border.width: flat ? 0 : Theme.outlineWidth
    border.color: Theme.withAlpha(highlighted ? Theme.primary : Theme.outline, highlighted ? 0.6 : 0.36)
    Accessible.name: [label, subtitle, statusLabel].filter(Boolean).join(", ")
    Row {
        id: rowContent
        x: Theme.spacingM
        width: Math.max(0, parent.width - 2 * x)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        Rectangle {
            width: Theme.iconSizeMedium; height: width
            anchors.verticalCenter: parent.verticalCenter
            radius: Math.min(8, Theme.cornerRadius)
            color: "transparent"
            DIcon { anchors.centerIn: parent; name: root.glyph; size: Theme.iconSizeSmall; color: Theme.surfaceText }
        }
        Column {
            width: Math.max(0, rowContent.width - Theme.iconSizeMedium - indicator.width - (wideStatus.visible ? wideStatus.width + rowContent.spacing : 0) - 2 * rowContent.spacing)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            StyledText { width: parent.width; text: root.label; color: Theme.surfaceText; wrapMode: Text.Wrap; textFormat: Text.PlainText; font.weight: Theme.fontWeightMedium }
            StyledText { width: parent.width; text: root.subtitle; textFormat: Text.PlainText; visible: text !== ""; color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.Wrap }
            StyledText { width: parent.width; text: root.statusLabel; visible: root.stacked && text !== ""; color: root.statusInk; font.pixelSize: Theme.fontSizeSmall; wrapMode: Text.Wrap }
        }
        StyledText {
            id: wideStatus
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.stacked && text !== ""
            text: root.statusLabel; color: root.statusInk; font.pixelSize: Theme.fontSizeSmall
        }
        DIcon {
            id: indicator
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.iconSizeSmall
            name: I18n.isRtl && root.trailingIcon === "chevron_right" ? "chevron_left" : root.trailingIcon
            size: Theme.iconSizeSmall
            color: root.highlighted ? Theme.primary : Theme.surfaceVariantText
        }
    }
}
