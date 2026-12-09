// Compact Today app row; depends on DMS grouped controls, archived icons and shared duration formatting.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

DListItem {
    id: root
    required property var app
    property string metric: "screen_time"
    readonly property string formattedValue: Format.measurement(app.observed === false ? null : app.seconds, metric)
    signal inspectRequested(string appId)
    surfaceColor: Theme.surfaceContainerHigh
    implicitHeight: Math.max(appIcon.height, labels.implicitHeight) + Theme.spacingM * 2
    height: implicitHeight
    Accessible.name: (app.name || app.id) + ", " + formattedValue
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
    onClicked: root.inspectRequested(app.canonical_id ?? app.id)
    ArchivedAppIcon {
        id: appIcon
        app: root.app
        iconSize: Theme.iconSizeLarge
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
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            StyledText {
                id: durationLabel
                text: root.formattedValue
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
                color: Theme.withAlpha(Theme.withAlpha(Theme.surfaceText, 0.62), 0.12)
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, (root.app.share || 0) / 100))
                    height: parent.height
                    radius: parent.radius
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                }
            }
            StyledText {
                id: shareLabel
                text: root.app.observed === false ? "—" : (root.app.share || 0).toLocaleString(Qt.locale(), "f", 1) + "%"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
            }
        }
    }
    DIcon {
        id: chevron
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron_right"
        size: Theme.iconSizeSmall
        color: Theme.withAlpha(Theme.surfaceText, 0.62)
    }
}
