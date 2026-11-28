// Scannable usage row with a large app icon and readable values. Depends on archived icons and DMS list roles.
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
    readonly property string change: omitComparison || !app.delta?.seconds ? "" : Format.delta(app.delta)
    readonly property real appIconSize: Math.max(Theme.iconSizeLarge, Theme.fontSizeLarge * 2.25)
    signal inspectRequested(string appId)

    height: Math.max(appIconSize, names.implicitHeight, numbers.implicitHeight) + Theme.spacingM * 2
    surfaceColor: Theme.surfaceContainerHigh
    tooltipText: appName
    Accessible.name: [appName, duration, share, change].filter(Boolean).join(", ")
    Accessible.description: I18n.trFor("wellbeingInsights", "View statistics")
    onClicked: inspectRequested(app.canonical_id ?? app.id)

    Row {
        anchors.fill: parent
        anchors.leftMargin: Theme.spacingM
        anchors.rightMargin: Theme.spacingM
        spacing: Theme.spacingL
        ArchivedAppIcon {
            anchors.verticalCenter: parent.verticalCenter
            app: root.app
            iconSize: root.appIconSize
        }
        Column {
            id: names
            width: Math.max(0, parent.width - root.appIconSize - Theme.iconSizeMedium - numbers.width - parent.spacing * 3)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXXS
            StyledText { width: parent.width; text: root.appName; font.pixelSize: Theme.fontSizeXLarge; font.weight: Theme.fontWeightMedium; color: root.contentColor; elide: Text.ElideRight }
            StyledText { width: parent.width; text: root.share; color: root.supportingContentColor; font.pixelSize: Theme.fontSizeMedium; elide: Text.ElideRight }
        }
        Column {
            id: numbers
            width: Math.min(parent.width * 0.38, Math.max(durationLabel.implicitWidth, changeLabel.implicitWidth))
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXXS
            StyledText { id: durationLabel; width: parent.width; text: root.duration; horizontalAlignment: I18n.isRtl ? Text.AlignLeft : Text.AlignRight; color: root.contentColor; font.pixelSize: Theme.fontSizeXLarge; font.weight: Theme.fontWeightMedium; elide: Text.ElideRight }
            StyledText { id: changeLabel; width: parent.width; visible: text !== ""; text: root.change; horizontalAlignment: durationLabel.horizontalAlignment; color: root.supportingContentColor; font.pixelSize: Theme.fontSizeMedium; elide: Text.ElideRight }
        }
        DIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: I18n.isRtl ? "chevron_left" : "chevron_right"
            size: Theme.iconSizeMedium
            color: root.supportingContentColor
        }
    }
}
