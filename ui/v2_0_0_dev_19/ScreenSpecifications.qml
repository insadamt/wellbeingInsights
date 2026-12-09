// Shows the last reported output mode, scale, EDID dimensions, orientation, and live connection state.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property var screens: []
    property bool embedded: false
    spacing: Theme.spacingS

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function specs(screen) {
        const unavailable = tr("Unavailable");
        const orientation = [tr("Normal"), tr("90°"), tr("180°"), tr("270°"),
            tr("Flipped"), tr("Flipped 90°"), tr("Flipped 180°"), tr("Flipped 270°")];
        return [
            {label: tr("Resolution"), value: screen.width && screen.height ? screen.width + " × " + screen.height : unavailable},
            {label: tr("Refresh rate"), value: screen.refresh && screen.width ? Number(screen.refresh).toLocaleString(Qt.locale(), "f", 2) + " Hz" : unavailable},
            {label: tr("Dimensions"), value: screen.mm_width && screen.mm_height ? screen.mm_width + " × " + screen.mm_height + " mm" : unavailable},
            {label: tr("Scale"), value: screen.scale && screen.geometry_observed ? Math.round(screen.scale * 100) + "%" : unavailable},
            {label: tr("Orientation"), value: screen.geometry_observed ? orientation[screen.transform] : unavailable}
        ];
    }

    Repeater {
        model: root.screens
        DCard {
            id: card
            required property var modelData
            width: root.width
            objectName: "digitalActivityScreenSpecsCard"
            implicitHeight: body.implicitHeight + 2 * pad
            pad: root.embedded ? 0 : Theme.spacingM
            color: root.embedded ? "transparent" : Theme.surfaceContainerHigh
            border.width: root.embedded ? 0 : Theme.outlineWidth
            border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
            Column {
                id: body
                width: parent.width
                spacing: Theme.spacingS
                StyledText {
                    width: parent.width
                    text: (card.modelData.label || card.modelData.name) + (card.modelData.connector ? " · " + card.modelData.connector : "")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.weight: Theme.fontWeightMedium
                }
                StyledText {
                    text: card.modelData.status === "connected"
                        ? (card.modelData.on ? root.tr("Connected · On") : root.tr("Connected · Off"))
                        : card.modelData.status === "disconnected" ? root.tr("Disconnected") : root.tr("Connection status unavailable")
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                }
                Flow {
                    width: parent.width
                    spacing: Theme.spacingM
                    Repeater {
                        model: root.specs(card.modelData)
                        Column {
                            required property var modelData
                            spacing: Theme.spacingXS
                            StyledText { text: parent.modelData.label; font.pixelSize: Theme.fontSizeSmall; color: Theme.withAlpha(Theme.surfaceText, 0.62) }
                            StyledText { text: parent.modelData.value }
                        }
                    }
                }
            }
        }
    }
}
