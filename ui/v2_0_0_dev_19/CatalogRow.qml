// One app of the catalog: icon, name, how it is installed, its use so far and when it was last used.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Ink.js" as Ink
import "Presentation.js" as Dates
import "Sources.js" as Sources

T.AbstractButton {
    id: root
    property var app: null
    property bool selecting: false
    property bool chosen: false
    property bool wide: true
    // Room for the day of last use beside the total.
    property bool dated: true
    property bool last: false
    readonly property var sources: app?.sources ?? []
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    height: Theme.fontSizeMedium * 3.4
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    text: Sources.title(app)
    Accessible.role: selecting ? Accessible.CheckBox : Accessible.Button
    Accessible.checked: chosen
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    Rectangle {
        x: -Theme.spacingS
        width: parent.width + Theme.spacingS * 2
        height: parent.height
        radius: Theme.cornerRadius / 2
        color: Theme.withAlpha(Theme.surfaceText, root.down ? 0.1 : root.chosen ? Ink.raised : root.hovered || root.visualFocus ? Ink.hover : 0)
        FocusRing { visible: root.visualFocus }
    }
    Rectangle { visible: !root.last; anchors.bottom: parent.bottom; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line * 0.7) }
    DIcon {
        id: box
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        // Slides in from the edge, so choosing apps does not make the list jump.
        width: root.selecting ? Theme.iconSizeMedium + Theme.spacingM : 0
        clip: true
        name: root.chosen ? "check_box" : "check_box_outline_blank"
        filled: root.chosen
        size: Theme.iconSizeMedium
        color: Theme.withAlpha(Theme.surfaceText, root.chosen ? 1 : Ink.secondary)
        Behavior on width { enabled: !DCommon.Style.reduceMotion; Settle { quick: true } }
    }
    ArchivedAppIcon { id: icon; anchors.left: box.right; anchors.verticalCenter: parent.verticalCenter; app: root.app; iconSize: Theme.iconSize }
    StyledText {
        horizontalAlignment: Text.AlignLeft
        anchors.left: icon.right
        anchors.leftMargin: Theme.spacingM
        anchors.right: installed.left
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        textFormat: Text.PlainText
        wrapMode: Text.NoWrap
    }
    Caption {
        id: installed
        anchors.right: used.left
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        width: root.wide ? Theme.fontSizeMedium * 11 : 0
        visible: root.wide
        text: root.sources.length > 1 ? root.tr("Combined from %1").arg(root.sources.length) : root.sources.length ? Sources.kind(root.sources[0], value => root.tr(value)) || "—" : ""
        font.pixelSize: Theme.fontSizeSmall + 1
    }
    StyledText {
        id: used
        anchors.right: seen.left
        anchors.rightMargin: Theme.spacingM
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.fontSizeMedium * 5
        horizontalAlignment: Text.AlignRight
        text: root.app ? root.app.seconds > 0 ? Dates.compactDuration(root.app.seconds) : "—" : ""
        color: Theme.withAlpha(Theme.surfaceText, (root.app?.seconds ?? 0) > 0 ? 1 : Ink.tertiary)
        font.features: ({tnum: 1})
        wrapMode: Text.NoWrap
    }
    Caption {
        id: seen
        anchors.right: chevron.left
        anchors.rightMargin: Theme.spacingS
        anchors.verticalCenter: parent.verticalCenter
        visible: root.dated
        width: root.dated ? Theme.fontSizeMedium * 6 : 0
        horizontalAlignment: Text.AlignRight
        text: root.app?.last_used ? Dates.parseDate(root.app.last_used)?.toLocaleDateString(Qt.locale(), "d MMM yyyy") ?? "" : root.app ? root.tr("never") : ""
        font.pixelSize: Theme.fontSizeSmall + 1
        font.features: ({tnum: 1})
    }
    DIcon { id: chevron; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; opacity: root.selecting ? 0 : 1; name: I18n.isRtl ? "chevron_left" : "chevron_right"; size: Theme.iconSizeSmall; color: Theme.withAlpha(Theme.surfaceText, root.hovered ? 1 : Ink.tertiary) }
}
