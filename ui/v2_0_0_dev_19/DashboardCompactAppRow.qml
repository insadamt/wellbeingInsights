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
    implicitHeight: Math.max(Theme.iconSize, Theme.fontSizeMedium) + Theme.spacingS * 2
    height: implicitHeight
    Accessible.name: (app.name || app.id) + ", " + Format.measurement(app.observed === false ? null : app.seconds, metric)
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
    onClicked: inspectRequested(app.canonical_id ?? app.id)
    ArchivedAppIcon { id: icon; app: root.app; iconSize: Theme.iconSize; anchors.left: parent.left; anchors.leftMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter }
    StyledText { id: value; anchors.right: parent.right; anchors.rightMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, parent.width * 0.4); text: Format.measurement(root.app.observed === false ? null : root.app.seconds, root.metric); color: Theme.withAlpha(Theme.surfaceText, 0.62); font.pixelSize: Theme.fontSizeMedium; horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft; wrapMode: Text.NoWrap }
    StyledText { anchors.left: icon.right; anchors.leftMargin: Theme.spacingS; anchors.right: value.left; anchors.rightMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter; text: root.app.name || root.app.id; font.pixelSize: Theme.fontSizeMedium; elide: Text.ElideRight; wrapMode: Text.NoWrap }
}
