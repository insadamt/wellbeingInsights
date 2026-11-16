// Compact dashboard app row with bounded share meter; depends on DMS grouped rows, archived icons and revised delta tags.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Format

DListItem {
    id: root
    required property var app
    property var comparison: null
    readonly property bool narrow: width < 460
    signal inspectRequested(string appId)
    height: Math.max(appIcon.height, names.implicitHeight, values.implicitHeight) + Theme.spacingM * 2
    Accessible.name: app.name + ", " + Format.compactDuration(app.seconds)
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
    onClicked: root.inspectRequested(app.canonical_id ?? app.id)
    ArchivedAppIcon {
        id: appIcon
        app: root.app
        iconSize: Theme.iconSizeLarge
        anchors.left: parent.left; anchors.leftMargin: Theme.spacingM; anchors.verticalCenter: parent.verticalCenter
    }
    Column {
        id: names
        anchors.left: appIcon.right; anchors.leftMargin: Theme.spacingM; anchors.right: values.left; anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        StyledText { width: parent.width; text: root.app.name || root.app.id; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
        Row {
            spacing: Theme.spacingS
            Rectangle {
                width: Math.min(96, names.width * 0.45); height: Theme.spacingXS; radius: height / 2
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.withAlpha(Theme.primary, Theme.stateLayerFocus)
                Rectangle { width: parent.width * Math.max(0, Math.min(1, root.app.share / 100)); height: parent.height; radius: parent.radius; color: Theme.primary }
            }
            StyledText { text: root.app.share.toLocaleString(Qt.locale(), "f", 1) + "%"; font.pixelSize: Theme.fontSizeSmall; color: Theme.surfaceVariantText }
        }
        DeltaBadge { width: Math.min(implicitWidth, parent.width); visible: root.narrow; delta: root.app.delta; comparison: root.comparison }
    }
    Column {
        id: values
        anchors.right: chevron.left; anchors.rightMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter
        width: root.narrow ? Theme.fontSizeMedium * 5 : Math.min(root.width * 0.42, Math.max(tag.implicitWidth, Theme.fontSizeMedium * 7))
        spacing: Theme.spacingS
        StyledText { anchors.right: parent.right; text: Format.compactDuration(root.app.seconds); font.weight: Theme.fontWeightMedium }
        DeltaBadge { id: tag; anchors.right: parent.right; width: Math.min(implicitWidth, parent.width); visible: !root.narrow; delta: root.app.delta; comparison: root.comparison }
    }
    DIcon { id: chevron; anchors.right: parent.right; anchors.rightMargin: Theme.spacingM; anchors.verticalCenter: parent.verticalCenter; name: "chevron_right"; size: Theme.iconSizeSmall; color: Theme.surfaceVariantText }
}
