// One app of today on the dashboard: icon, name and value, over a hairline that shows its size beside the others.
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Presentation.js" as Format
import "Sources.js" as Sources

T.AbstractButton {
    id: root
    objectName: "wellbeingDashboardAppRow"
    required property var app
    property string metric: "screen_time"
    property real most: 1
    signal inspectRequested(string appId)
    text: Sources.title(app)
    implicitHeight: Theme.iconSize + Theme.spacingS * 2
    height: implicitHeight
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text + ", " + value.text
    onClicked: inspectRequested(app.canonical_id ?? app.id)
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    Rectangle { anchors.fill: parent; radius: Theme.cornerRadius / 2; color: Theme.withAlpha(Theme.surfaceText, root.down ? 0.12 : root.hovered ? Ink.hover : 0); FocusRing { visible: root.visualFocus } }
    ArchivedAppIcon { id: icon; app: root.app; iconSize: Theme.iconSize; anchors.left: parent.left; anchors.leftMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter }
    StyledText { horizontalAlignment: Text.AlignLeft; anchors.left: icon.right; anchors.leftMargin: Theme.spacingS + 2; anchors.right: value.left; anchors.rightMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -2; text: root.text; textFormat: Text.PlainText; wrapMode: Text.NoWrap }
    StyledText { id: value; anchors.right: parent.right; anchors.rightMargin: Theme.spacingS; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -2; text: Format.measurement(root.app.observed === false ? null : root.app.seconds, root.metric); font.features: ({tnum: 1}); wrapMode: Text.NoWrap }
    Rectangle {
        anchors.left: icon.right
        anchors.leftMargin: Theme.spacingS + 2
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: (parent.width - icon.x - icon.width - Theme.spacingS * 2 - 2) * Math.max(0, Math.min(1, (root.app.seconds ?? 0) / root.most))
        height: 2
        radius: 1
        color: Theme.withAlpha(Theme.surfaceText, root.hovered ? 0.8 : 0.42)
        Behavior on width { Settle {} }
    }
}
