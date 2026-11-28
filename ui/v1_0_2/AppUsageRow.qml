// Compact usage result with the app name, share, and comparison. Depends on archived icons and DMS list roles.
import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import "Presentation.js" as Format

DListItem {
    id: root
    property var app: ({id: "", seconds: 0, share: 0, delta: null})
    property bool omitComparison: false
    readonly property string appName: app.name ?? WellbeingService.appName(app.id)
    readonly property string duration: Format.compactDuration(app.seconds)
    readonly property string share: Number(app.share ?? 0).toLocaleString(Qt.locale(), "f", 1) + "%"
    readonly property string change: omitComparison || app.delta?.seconds == null ? "" : Format.delta(app.delta)
    signal inspectRequested(string appId)

    height: Math.max(Theme.iconSizeMedium, names.implicitHeight, numbers.implicitHeight) + Theme.spacingS * 2
    surfaceColor: Theme.surfaceContainerHigh
    tooltipText: appName
    Accessible.name: [appName, duration, share, change].filter(Boolean).join(", ")
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
    onClicked: inspectRequested(app.canonical_id ?? app.id)

    Row {
        anchors.fill: parent
        anchors.leftMargin: Theme.spacingM
        anchors.rightMargin: Theme.spacingM
        spacing: Theme.spacingM
        ArchivedAppIcon {
            anchors.verticalCenter: parent.verticalCenter
            app: root.app
            iconSize: Theme.iconSizeMedium
        }
        Column {
            id: names
            width: Math.max(0, parent.width - Theme.iconSizeMedium - Theme.iconSizeSmall - numbers.width - parent.spacing * 3)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXXS
            StyledText { width: parent.width; text: root.appName; font.weight: Theme.fontWeightMedium; color: root.contentColor; elide: Text.ElideRight }
            StyledText { width: parent.width; text: root.share; color: root.supportingContentColor; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight }
        }
        Column {
            id: numbers
            width: Math.min(parent.width * 0.38, Math.max(durationLabel.implicitWidth, changeLabel.implicitWidth))
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXXS
            StyledText { id: durationLabel; width: parent.width; text: root.duration; horizontalAlignment: I18n.isRtl ? Text.AlignLeft : Text.AlignRight; color: root.contentColor; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
            StyledText { id: changeLabel; width: parent.width; visible: text !== ""; text: root.change; horizontalAlignment: durationLabel.horizontalAlignment; color: root.supportingContentColor; font.pixelSize: Theme.fontSizeSmall; elide: Text.ElideRight }
        }
        DIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: I18n.isRtl ? "chevron_left" : "chevron_right"
            size: Theme.iconSizeSmall
            color: root.supportingContentColor
        }
    }
}
