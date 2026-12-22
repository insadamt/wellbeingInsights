// One app in the usage list: icon, name, share bar, time, share and change in fixed columns.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import qs.Services
import "Ink.js" as Ink
import "Presentation.js" as Format
import "Sources.js" as Sources

T.AbstractButton {
    id: root
    property var app: ({id: "", seconds: 0, share: 0, delta: null})
    property string metric: "screen_time"
    // Hidden until the comparison is like for like.
    property bool fair: true
    // Column widths come from the list, so its header and every row share them.
    property var columns: ({value: 72, share: 52, change: 64, bar: 200, showsChange: true, showsBar: true})
    property bool last: false
    readonly property string appName: Sources.title(app) || WellbeingService.appName(app.id)
    readonly property string formattedValue: Format.measurement(app.observed === false ? null : app.seconds, metric)
    readonly property real shareRatio: Math.min(1, Math.max(0, (app.share ?? 0) / 100))
    readonly property string shareText: app.observed === false ? "—" : (app.share ?? 0).toLocaleString(Qt.locale(), "f", (app.share ?? 0) >= 10 ? 0 : 1) + "%"
    signal inspectRequested(string appId)
    height: Theme.fontSizeMedium * 3.15
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    text: appName
    onClicked: inspectRequested(app.canonical_id ?? app.id)
    Accessible.name: appName + ", " + formattedValue + ", " + shareText
    Accessible.description: fair && app.delta?.seconds != null ? Format.delta(app.delta, metric) : ""
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    Rectangle {
        x: -Theme.spacingS
        width: parent.width + Theme.spacingS * 2
        height: parent.height
        radius: Theme.cornerRadius / 2
        color: Theme.withAlpha(Theme.surfaceText, root.down ? 0.1 : root.hovered || root.visualFocus ? Ink.hover : 0)
        Behavior on color { ColorAnimation { duration: Theme.shorterDuration } }
        FocusRing { visible: root.visualFocus }
    }
    Rectangle {
        visible: !root.last
        anchors.bottom: parent.bottom
        width: parent.width
        height: Theme.outlineWidth
        color: Theme.withAlpha(Theme.surfaceText, Ink.line * 0.7)
    }
    ArchivedAppIcon {
        id: icon
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        app: root.app
        iconSize: Theme.iconSize
    }
    StyledText {
        horizontalAlignment: Text.AlignLeft
        anchors.left: icon.right
        anchors.leftMargin: Theme.spacingM
        anchors.right: track.visible ? track.left : value.left
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        text: root.appName
        textFormat: Text.PlainText
        wrapMode: Text.NoWrap
    }
    Rectangle {
        id: track
        visible: root.columns.showsBar
        anchors.right: value.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.columns.bar
        height: 4
        radius: 2
        color: Theme.withAlpha(Theme.surfaceText, Ink.raised)
        Rectangle {
            x: I18n.isRtl ? parent.width - width : 0
            width: Math.max(root.shareRatio > 0 ? 2 : 0, parent.width * root.shareRatio)
            height: parent.height
            radius: 2
            color: Theme.withAlpha(Theme.surfaceText, 0.88)
        }
    }
    StyledText {
        id: value
        anchors.right: share.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.columns.value
        horizontalAlignment: Text.AlignRight
        text: root.formattedValue
        font.weight: Theme.fontWeightMedium
        font.features: ({tnum: 1})
        wrapMode: Text.NoWrap
    }
    Caption {
        id: share
        anchors.right: change.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.columns.share
        horizontalAlignment: Text.AlignRight
        text: root.shareText
        font.pixelSize: Theme.fontSizeSmall + 1
        font.features: ({tnum: 1})
    }
    Item {
        id: change
        anchors.right: chevron.left
        anchors.rightMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        visible: root.columns.showsChange
        width: visible ? root.columns.change : 0
        height: mark.height
        Change { id: mark; anchors.right: parent.right; visible: known && root.fair; delta: root.app.delta; exact: Format.deltaTime(root.app.delta, root.metric); focusPolicy: Qt.NoFocus }
    }
    DIcon {
        id: chevron
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        name: I18n.isRtl ? "chevron_left" : "chevron_right"
        size: Theme.iconSizeSmall
        color: Theme.withAlpha(Theme.surfaceText, root.hovered || root.visualFocus ? 1 : Ink.tertiary)
        transform: Translate { x: root.hovered ? I18n.isRtl ? -2 : 2 : 0; Behavior on x { Settle { quick: true } } }
    }
}
