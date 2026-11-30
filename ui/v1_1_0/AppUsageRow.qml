// Icon-led app statistics row; depends on DMS icon lookup, grouped-list roles, and delta badges.
import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import "Presentation.js" as Format

DListItem {
    id: root
    property var app: ({id: "", seconds: 0, share: 0, delta: null})
    property string metric: "screen_time"
    readonly property string formattedValue: Format.measurement(app.observed === false ? null : app.seconds, metric)
    signal inspectRequested(string appId)
    onClicked: inspectRequested(app.canonical_id ?? app.id)
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
    tooltipText: I18n.trFor("wellbeingInsights", "View statistics")
    property var comparison: null
    property string period: "day"
    property bool omitComparison: false
    readonly property bool compact: width < Theme.fontSizeMedium * 35
    readonly property string appName: app.name ?? WellbeingService.appName(app.id)
    height: Math.max(Theme.iconSizeLarge, compact ? nameBlock.implicitHeight : numbers.implicitHeight) + Theme.spacingM * 2
    surfaceColor: Theme.surfaceContainerHigh
    Accessible.name: appName + ", " + formattedValue + ", " + Format.delta(app.delta, metric)

    DIcon { anchors.right: parent.right; anchors.rightMargin: Theme.spacingM; anchors.verticalCenter: parent.verticalCenter; name: "chevron_right"; size: Theme.iconSizeSmall; color: Theme.surfaceVariantText }
    ArchivedAppIcon {
        id: appIcon
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        app: root.app
        iconSize: Theme.iconSizeLarge
    }
    Column {
        id: nameBlock
        anchors.left: appIcon.right
        anchors.leftMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        width: root.compact ? parent.width - x - Theme.spacingM - Theme.iconSizeSmall - Theme.spacingS : parent.width * 0.40 - x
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
                text: root.app.observed === false ? "—" : root.app.share.toLocaleString(Qt.locale(), "f", 1) + "%"
                color: root.supportingContentColor
                font.pixelSize: Theme.fontSizeSmall
            }
            StyledText {
                visible: root.compact
                text: root.formattedValue
                color: root.contentColor
                font.pixelSize: Theme.fontSizeSmall
            }
        }
        DeltaBadge { width: Math.min(implicitWidth, parent.width); visible: root.compact && !root.omitComparison; metric: root.metric; delta: root.app.delta; comparison: root.comparison; period: root.period }
        Rectangle {
            visible: root.compact
            width: parent.width
            height: Theme.spacingXS
            radius: height / 2
            color: Theme.withAlpha(Theme.surfaceVariantText, 0.12)
            Rectangle {
                width: parent.width * Math.min(1, Math.max(0, root.app.share / 100))
                height: parent.height
                radius: parent.radius
                color: Theme.surfaceVariantText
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
        color: Theme.withAlpha(Theme.surfaceVariantText, 0.12)
        Rectangle {
            width: parent.width * Math.min(1, Math.max(0, root.app.share / 100))
            height: parent.height
            radius: parent.radius
            color: Theme.surfaceVariantText
        }
    }
    Column {
        id: numbers
        visible: !root.compact
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingM + Theme.iconSizeSmall + Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        width: Math.min(root.width * 0.42, Math.max(root.omitComparison ? 0 : badge.implicitWidth, Theme.fontSizeMedium * 8))
        StyledText {
            anchors.right: parent.right
            text: root.formattedValue
            font.weight: Theme.fontWeightMedium
            color: root.contentColor
        }
        DeltaBadge { id: badge; anchors.right: parent.right; width: Math.min(implicitWidth, parent.width); visible: !root.omitComparison; metric: root.metric; delta: root.app.delta; comparison: root.comparison; period: root.period }
    }
}
