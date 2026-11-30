// Neutral metric card with a clear value hierarchy; depends on DMS card roles and DeltaBadge.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DCard {
    id: root
    property string label: ""
    property string value: ""
    property string detail: ""
    property string iconName: "schedule"
    property var delta: null
    property var comparison: null
    property string metric: "screen_time"
    property string period: "day"
    property bool omitComparison: false
    property bool showDelta: true
    property bool prominent: false
    Accessible.name: label + ", " + value
    color: Theme.surfaceContainerHigh
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: labels.implicitHeight + pad * 2
    radius: Theme.cornerRadius

    Column {
        id: labels
        width: parent.width
        spacing: Theme.spacingM
        Row {
            width: parent.width
            spacing: Theme.spacingS
            DIcon { name: root.iconName; size: Theme.iconSizeMedium; color: root.contentColor }
            StyledText {
                width: parent.width - Theme.iconSizeMedium - Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter
                text: root.label
                color: root.mutedColor
                font.pixelSize: Theme.fontSizeSmall
                elide: Text.ElideRight
            }
        }
        StyledText {
            width: parent.width
            text: root.value
            font.pixelSize: root.prominent ? Theme.fontSizeDisplay : Theme.fontSizeXXLarge
            font.weight: Theme.fontWeightMedium
            color: root.contentColor
            minimumPixelSize: Theme.fontSizeLarge
            fontSizeMode: Text.HorizontalFit
            elide: Text.ElideRight
        }
        DeltaBadge {
            width: Math.min(implicitWidth, parent.width)
            visible: root.showDelta && !root.omitComparison
            metric: root.metric
            delta: root.delta
            comparison: root.comparison
            period: root.period
        }
        StyledText {
            visible: !root.showDelta && root.detail !== ""
            width: parent.width
            text: root.detail || "—"
            color: root.mutedColor
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
        }
    }
}
