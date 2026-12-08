// Elevated metric card with tonal icon badge, responsive hero layout, and DeltaBadge.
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
    property string changeText: ""
    property string missingComparisonText: I18n.trFor("wellbeingInsights", "No comparison")
    property bool neutralDelta: false
    property string metric: "screen_time"
    property string period: "day"
    property bool omitComparison: false
    property bool showDelta: true
    property bool prominent: false
    property bool horizontalHero: false
    property bool grouped: false
    property bool valueFirst: false
    // Pages whose changes are neither good nor bad (AI Activity) may override the comparison colours.
    property var increaseColor: undefined
    property var decreaseColor: undefined
    pad: grouped ? 0 : Theme.spacingM
    Accessible.name: label + ", " + value
    color: grouped ? "transparent" : prominent ? Qt.tint(Theme.surfaceContainerHigh, Theme.withAlpha(Theme.primary, 0.06)) : Theme.surfaceContainerHigh
    border.width: grouped ? 0 : Theme.outlineWidth
    border.color: prominent ? Theme.withAlpha(Theme.primary, 0.3) : Theme.withAlpha(Theme.outline, Theme.stateLayerFocus * 2)
    implicitHeight: (horizontalHero ? heroLayout.implicitHeight : labels.implicitHeight) + pad * 2
    radius: Theme.cornerRadius

    Item {
        id: heroLayout
        visible: root.horizontalHero
        width: parent.width
        implicitHeight: Math.max(leftHero.implicitHeight, rightHero.implicitHeight)
        Column {
            id: leftHero
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - rightHero.width - Theme.spacingM)
            spacing: Theme.spacingS
            Row {
                width: parent.width
                spacing: Theme.spacingS
                Rectangle {
                    width: root.grouped ? 18 : 28; height: width
                    radius: Math.min(Theme.cornerRadius, 8)
                    color: root.grouped ? "transparent" : Theme.withAlpha(root.prominent ? Theme.primary : Theme.surfaceVariantText, 0.14)
                    anchors.verticalCenter: parent.verticalCenter
                    DIcon { anchors.centerIn: parent; name: root.iconName; size: Theme.iconSizeSmall; color: root.prominent ? Theme.primary : root.contentColor }
                }
                StyledText {
                    width: Math.max(0, parent.width - (root.grouped ? 18 : 28) - Theme.spacingS)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.label
                    color: root.mutedColor
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
            }
            StyledText {
                width: parent.width
                text: root.value
                font.pixelSize: Theme.fontSizeDisplay
                font.weight: Theme.fontWeightMedium
                color: root.contentColor
                minimumPixelSize: Theme.fontSizeLarge
                fontSizeMode: Text.HorizontalFit
                elide: Text.ElideRight
            }
        }
        Column {
            id: rightHero
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(parent.width * 0.45, Math.max(heroBadge.singleLineWidth, heroDetail.implicitWidth))
            spacing: Theme.spacingXS
            DeltaBadge {
                id: heroBadge
                anchors.right: parent.right
                width: Math.min(singleLineWidth, parent.width)
                visible: root.showDelta && !root.omitComparison
                changeText: root.changeText
                missingComparisonText: root.missingComparisonText
                increaseColor: root.increaseColor ?? (root.neutralDelta ? Theme.primary : Theme.error)
                decreaseColor: root.decreaseColor ?? (root.neutralDelta ? Theme.primary : (darkSurface ? "#66BB6A" : "#1B7A37"))
                metric: root.metric
                delta: root.delta
                comparison: root.comparison
                period: root.period
            }
            StyledText {
                id: heroDetail
                anchors.right: parent.right
                visible: !root.showDelta && root.detail !== ""
                text: root.detail || "—"
                color: root.mutedColor
                font.pixelSize: Theme.fontSizeSmall
                elide: Text.ElideRight
            }
        }
    }

    Column {
        id: labels
        visible: !root.horizontalHero
        width: parent.width
        spacing: Theme.spacingS
        StyledText {
            visible: root.valueFirst
            width: parent.width
            text: root.value
            font.pixelSize: Theme.fontSizeXXLarge
            font.weight: Theme.fontWeightMedium
            minimumPixelSize: Theme.fontSizeMedium
            fontSizeMode: Text.HorizontalFit
            elide: Text.ElideRight
        }
        Row {
            width: parent.width
            spacing: Theme.spacingS
            Rectangle {
                width: root.grouped || root.valueFirst ? 18 : 28; height: width
                radius: Math.min(Theme.cornerRadius, 8)
                color: root.grouped || root.valueFirst ? "transparent" : Theme.withAlpha(root.prominent ? Theme.primary : Theme.surfaceVariantText, 0.14)
                anchors.verticalCenter: parent.verticalCenter
                DIcon { anchors.centerIn: parent; name: root.iconName; size: Theme.iconSizeSmall; color: root.prominent ? Theme.primary : root.contentColor }
            }
            StyledText {
                width: Math.max(0, parent.width - (root.grouped || root.valueFirst ? 18 : 28) - Theme.spacingS)
                anchors.verticalCenter: parent.verticalCenter
                text: root.label
                color: root.mutedColor
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
                wrapMode: root.grouped || root.valueFirst ? Text.WordWrap : Text.NoWrap
                maximumLineCount: root.grouped || root.valueFirst ? 2 : 1
                elide: Text.ElideRight
            }
        }
        StyledText {
            visible: !root.valueFirst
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
            width: Math.min(singleLineWidth, parent.width)
            visible: root.showDelta && !root.omitComparison
            changeText: root.changeText
                missingComparisonText: root.missingComparisonText
            increaseColor: root.increaseColor ?? (root.neutralDelta ? Theme.primary : Theme.error)
            decreaseColor: root.decreaseColor ?? (root.neutralDelta ? Theme.primary : (darkSurface ? "#66BB6A" : "#1B7A37"))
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
