// Compact Today app row; depends on DMS grouped controls, archived icons and shared duration formatting.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

DListItem {
    id: root
    required property var app
    signal inspectRequested(string appId)
    surfaceColor: Theme.surfaceContainerHigh
    implicitHeight: Math.max(appIcon.height, labels.implicitHeight) + Theme.spacingM * 2
    height: implicitHeight
    Accessible.name: (app.name || app.id) + ", " + Format.compactDuration(app.seconds)
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
    onClicked: root.inspectRequested(app.canonical_id ?? app.id)
    ArchivedAppIcon {
        id: appIcon
        app: root.app
        iconSize: Math.max(Theme.iconSizeLarge, Theme.fontSizeLarge * 2.25)
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
    }
    Column {
        id: labels
        anchors.left: appIcon.right
        anchors.leftMargin: Theme.spacingM
        anchors.right: chevron.left
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        Row {
            width: parent.width
            spacing: Theme.spacingM
            StyledText {
                width: Math.max(0, parent.width - durationLabel.width - parent.spacing)
                text: root.app.name || root.app.id
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            StyledText {
                id: durationLabel
                text: Format.compactDuration(root.app.seconds)
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
            }
        }
        Row {
            width: parent.width
            spacing: Theme.spacingM
            Rectangle {
                width: Math.max(0, parent.width - shareLabel.width - parent.spacing)
                height: Theme.spacingXXS
                radius: height / 2
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.withAlpha(Theme.surfaceVariantText, 0.12)
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, (root.app.share || 0) / 100))
                    height: parent.height
                    radius: parent.radius
                    color: Theme.surfaceVariantText
                }
            }
            StyledText {
                id: shareLabel
                text: (root.app.share || 0).toLocaleString(Qt.locale(), "f", 1) + "%"
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.surfaceVariantText
            }
        }
    }
    DIcon {
        id: chevron
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        name: I18n.isRtl ? "chevron_left" : "chevron_right"
        size: Theme.iconSizeSmall
        color: Theme.surfaceVariantText
    }
}
