// Compact dashboard app row; depends on archived icons, DMS controls and activity formatting.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

DListItem {
    id: root
    required property var app
    property string metric: "screen_time"
    signal inspectRequested(string appId)
    surfaceColor: "transparent"
    border.width: 0
    implicitHeight: Math.max(Theme.iconSize, Theme.fontSizeMedium) + Theme.spacingS * 2
    height: implicitHeight
    Accessible.name: (app.name || app.id) + ", " + Format.measurement(app.observed === false ? null : app.seconds, metric)
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
    onClicked: inspectRequested(app.canonical_id ?? app.id)
    ArchivedAppIcon { id: icon; app: root.app; iconSize: Theme.iconSize; anchors.left: parent.left; anchors.leftMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter }
    StyledText { id: value; anchors.right: parent.right; anchors.rightMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter; text: Format.measurement(root.app.observed === false ? null : root.app.seconds, root.metric); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
    StyledText { anchors.left: icon.right; anchors.leftMargin: Theme.spacingS; anchors.right: value.left; anchors.rightMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter; text: root.app.name || root.app.id; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    Rectangle {
        anchors.left: icon.right
        anchors.leftMargin: Theme.spacingS
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingS
        anchors.bottom: parent.bottom
        height: 2
        radius: height / 2
        color: Theme.withAlpha(Theme.surfaceText, 0.08)
        Rectangle { width: parent.width * Math.max(0, Math.min(1, (root.app.share || 0) / 100)); height: parent.height; radius: height / 2; color: Theme.withAlpha(Theme.primary, 0.7) }
    }
}
