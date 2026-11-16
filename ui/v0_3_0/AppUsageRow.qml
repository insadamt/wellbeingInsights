// Icon-led app statistics row; depends on DMS icon lookup, grouped-list roles, and delta badges.
import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.ControlCenter.Widgets
import "Presentation.js" as Format

DListItem {
    id: root
    property var app: ({id: "", seconds: 0, share: 0, delta: null})
    property var comparison: null
    property bool omitComparison: false
    readonly property bool compact: width < Theme.fontSizeMedium * 35
    readonly property string appName: WellbeingService.appName(app.id)
    height: Math.max(Theme.iconSizeLarge, compact ? nameBlock.implicitHeight : numbers.implicitHeight) + Theme.spacingM * 2
    surfaceColor: Theme.surfaceContainerHigh
    Accessible.name: appName + ", " + Format.compactDuration(app.seconds) + ", " + Format.delta(app.delta)

    CcAppIcon {
        id: appIcon
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        appId: root.app.id
        iconSize: Theme.iconSizeLarge
    }
    Column {
        id: nameBlock
        anchors.left: appIcon.right
        anchors.leftMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        width: root.compact ? parent.width - x - Theme.spacingM : parent.width * 0.40 - x
        spacing: Theme.spacingS
        StyledText {
            width: parent.width
            text: root.appName
            font.weight: Theme.fontWeightMedium
            color: root.contentColor
            elide: Text.ElideRight
        }
        Row {
            spacing: Theme.spacingS
            StyledText {
                text: root.app.share.toLocaleString(Qt.locale(), "f", 1) + "%"
                color: root.supportingContentColor
                font.pixelSize: Theme.fontSizeSmall
            }
            StyledText {
                visible: root.compact
                text: Format.compactDuration(root.app.seconds)
                color: root.contentColor
                font.pixelSize: Theme.fontSizeSmall
            }
        }
        DeltaBadge { width: Math.min(implicitWidth, parent.width); visible: root.compact && !root.omitComparison; delta: root.app.delta; comparison: root.comparison }
        Rectangle {
            visible: root.compact
            width: parent.width
            height: Theme.spacingXS
            radius: height / 2
            color: Theme.withAlpha(Theme.primary, Theme.stateLayerFocus)
            Rectangle {
                width: parent.width * Math.min(1, Math.max(0, root.app.share / 100))
                height: parent.height
                radius: parent.radius
                color: Theme.primary
            }
        }
    }
    Rectangle {
        visible: !root.compact
        anchors.left: nameBlock.right
        anchors.leftMargin: Theme.spacingL
        anchors.right: numbers.left
        anchors.rightMargin: Theme.spacingL
        anchors.verticalCenter: parent.verticalCenter
        height: Theme.spacingS
        radius: height / 2
        color: Theme.withAlpha(Theme.primary, Theme.stateLayerFocus)
        Rectangle {
            width: parent.width * Math.min(1, Math.max(0, root.app.share / 100))
            height: parent.height
            radius: parent.radius
            color: Theme.primary
        }
    }
    Column {
        id: numbers
        visible: !root.compact
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        width: Math.max(root.omitComparison ? 0 : badge.implicitWidth, Theme.fontSizeMedium * 8)
        StyledText {
            anchors.right: parent.right
            text: Format.compactDuration(root.app.seconds)
            font.weight: Theme.fontWeightMedium
            color: root.contentColor
        }
        DeltaBadge { id: badge; anchors.right: parent.right; visible: !root.omitComparison; delta: root.app.delta; comparison: root.comparison }
    }
}
