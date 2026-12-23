// One saved device: what it is, how it connects, whether it is here now, and a way to its activity.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels
import "Ink.js" as Ink
import "Presentation.js" as Dates
import "Tone.js" as Tone

T.AbstractButton {
    id: root
    property var device: null
    property var now: new Date()
    property bool last: false
    readonly property var identities: device?.identities ?? []
    readonly property string status: identities.some(item => item.status === "connected") ? "connected" : identities.some(item => item.status === "unavailable") ? "unavailable" : "disconnected"
    readonly property string seen: identities.map(item => item.last_seen ?? "").sort().pop() ?? ""
    signal activityRequested()
    height: Theme.fontSizeMedium * 3.9
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    text: device?.name ?? ""
    Accessible.name: text + ", " + statusText.text
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    Rectangle {
        x: -Theme.spacingS
        width: parent.width + Theme.spacingS * 2
        height: parent.height
        radius: Theme.cornerRadius / 2
        color: Theme.withAlpha(Theme.surfaceText, root.down ? 0.1 : root.hovered || root.visualFocus ? Ink.hover : 0)
        FocusRing { visible: root.visualFocus }
    }
    Rectangle { visible: !root.last; anchors.bottom: parent.bottom; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line * 0.7) }
    DIcon { id: glyph; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; name: Labels.icon(root.device?.kind); size: Theme.iconSize; color: Theme.withAlpha(Theme.surfaceText, 0.85) }
    Column {
        anchors.left: glyph.right
        anchors.leftMargin: Theme.spacingM
        anchors.right: statusRow.left
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        StyledText { horizontalAlignment: Text.AlignLeft; width: parent.width; text: root.text; textFormat: Text.PlainText; wrapMode: Text.NoWrap }
        Caption {
            width: parent.width
            text: [Labels.transports(root.device).filter(value => value !== "unknown").map(value => root.tr(Labels.transport(value))).join(", "),
                root.identities.map(item => item.connector ?? "").filter(value => value).join(", "),
                root.identities.length > 1 ? root.tr("%1 combined").arg(root.identities.length) : ""].filter(part => part).join(" · ") || root.tr("Built in")
        }
    }
    Row {
        id: statusRow
        anchors.right: activity.left
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingXS + 2
        Rectangle { anchors.verticalCenter: parent.verticalCenter; visible: root.status === "connected"; width: 7; height: 7; radius: 4; color: Tone.decrease(Theme) }
        Caption {
            id: statusText
            text: root.status === "connected" ? root.tr("Connected") : root.status === "unavailable" ? root.tr("Not checked") : root.seen ? root.tr("Seen %1").arg(Dates.since(root.seen, root.now, value => root.tr(value), Qt.locale())) : root.tr("Not connected")
            color: Theme.withAlpha(Theme.surfaceText, root.status === "connected" ? 1 : Ink.secondary)
        }
    }
    DActionButton {
        id: activity
        objectName: "digitalActivityDeviceActivity"
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        iconName: "query_stats"
        iconColor: Theme.surfaceText
        tooltipText: root.tr("Show its activity")
        onClicked: root.activityRequested()
    }
}
