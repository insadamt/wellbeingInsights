// Two entries that are probably the same app. Both are described by how they are installed, because their names match.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Sources.js" as Sources

Item {
    id: root
    // {apps: [first, second], reason}
    property var pair: null
    property bool busy: false
    property bool last: false
    signal combineRequested()
    signal keepRequested()
    readonly property bool narrow: width < Theme.fontSizeMedium * 40
    height: Theme.fontSizeMedium * (narrow ? 6.6 : 4)
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function describe(app) {
        if (app.sources.length > 1) return tr("Combined from %1").arg(app.sources.length);
        return Sources.describe(app.sources[0], value => tr(value));
    }
    component Entry: Item {
        id: entry
        property var app: null
        height: Theme.fontSizeMedium * 3
        ArchivedAppIcon { id: icon; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; app: entry.app; iconSize: Theme.iconSize }
        Column {
            anchors.left: icon.right
            anchors.leftMargin: Theme.spacingS + 2
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; text: Sources.title(entry.app); textFormat: Text.PlainText; wrapMode: Text.NoWrap }
            Caption { width: parent.width; text: entry.app ? root.describe(entry.app) : ""; textFormat: Text.PlainText; elide: Text.ElideMiddle }
        }
    }
    Row {
        id: entries
        width: root.narrow ? parent.width : parent.width - actions.width - Theme.spacingM
        y: root.narrow ? Theme.spacingXS : (parent.height - height) / 2
        spacing: Theme.spacingS
        readonly property real half: (width - link.width - spacing * 2) / 2
        Entry { width: entries.half; app: root.pair?.apps[0] ?? null }
        DIcon { id: link; anchors.verticalCenter: parent.verticalCenter; name: "link"; size: Theme.iconSizeSmall; color: Theme.withAlpha(Theme.surfaceText, Ink.tertiary) }
        Entry { width: entries.half; app: root.pair?.apps[1] ?? null }
    }
    Row {
        id: actions
        anchors.right: parent.right
        y: root.narrow ? entries.y + entries.height + Theme.spacingXS : (parent.height - height) / 2
        spacing: Theme.spacingXS
        DButton { objectName: "wellbeingReviewSuggestion"; variant: "tonal"; buttonHeight: Theme.buttonHeightXS; text: root.tr("Combine"); enabled: !root.busy; onClicked: root.combineRequested() }
        DButton { objectName: "wellbeingDismissSuggestion"; variant: "text"; textColor: Theme.withAlpha(Theme.surfaceText, 0.8); buttonHeight: Theme.buttonHeightXS; text: root.tr("Keep apart"); enabled: !root.busy; onClicked: root.keepRequested() }
    }
    Rectangle { visible: !root.last; anchors.bottom: parent.bottom; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line * 0.7) }
}
