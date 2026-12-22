// Short ranked list: mark, name, share bar and figure in fixed columns. Rows open something when clickable.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

Column {
    id: root
    // {id, label, value, share (0..1), app? | logo? | icon?, delta?, exact?, objectName?}
    property var rows: []
    property bool opens: false
    // Adds a change column; only pass true when the comparison is like for like.
    property bool showsChange: false
    // Row under the pointer, or marked by something drawn beside the list.
    property string marked: ""
    signal pointed(string id)
    property real rowHeight: Theme.fontSizeMedium * 2.5
    // Wide enough for its longest value, so "130h 22m" is never cut.
    property real valueWidth: Theme.fontSizeMedium * Math.max(4.6, Math.min(7, Math.max(0, ...rows.map(row => String(row.value ?? "").length)) * 0.68))
    readonly property real changeWidth: showsChange ? Theme.fontSizeMedium * 4.2 : 0
    // The bar takes what the name can spare; a list too narrow for both keeps the name.
    readonly property real barWidth: Math.min(width * 0.28, width - valueWidth - changeWidth - Theme.iconSizeMedium - Theme.fontSizeMedium * 6.5 - Theme.spacingM * 2)
    signal opened(var row)

    Repeater {
        // A count keeps the delegates between reports, so bars and figures move instead of blinking.
        model: root.rows.length
        T.AbstractButton {
            id: line
            required property int index
            readonly property var row: root.rows[index] ?? ({})
            objectName: row.objectName ?? ""
            width: root.width
            height: root.rowHeight
            readonly property bool lit: hovered || visualFocus || root.marked !== "" && root.marked === row.id
            hoverEnabled: true
            focusPolicy: root.opens ? Qt.StrongFocus : Qt.NoFocus
            onHoveredChanged: root.pointed(hovered ? row.id ?? "" : "")
            text: row.label ?? ""
            Accessible.name: text + ", " + (row.value ?? "")
            onClicked: if (root.opens) root.opened(row)
            HoverHandler { enabled: root.opens; cursorShape: Qt.PointingHandCursor }
            Rectangle {
                x: -Theme.spacingS
                width: parent.width + Theme.spacingS * 2
                height: parent.height
                radius: Theme.cornerRadius / 2
                color: Theme.withAlpha(Theme.surfaceText, line.down && root.opens ? 0.1 : line.lit ? Ink.hover : 0)
                FocusRing { visible: line.visualFocus }
            }
            Item {
                id: mark
                readonly property bool used: !!line.row.app || !!line.row.logo || !!line.row.icon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: used ? Theme.iconSizeMedium : 0
                height: Theme.iconSizeMedium
                Loader { anchors.fill: parent; active: !!line.row.app; sourceComponent: ArchivedAppIcon { app: line.row.app; iconSize: Theme.iconSizeMedium } }
                Image { anchors.centerIn: parent; width: Theme.iconSizeSmall + 2; height: width; visible: !!line.row.logo; source: line.row.logo ?? ""; sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectFit }
                DIcon { anchors.centerIn: parent; visible: !line.row.app && !line.row.logo && !!line.row.icon; name: line.row.icon ?? ""; size: Theme.iconSizeSmall + 2; color: Theme.withAlpha(Theme.surfaceText, 0.8) }
            }
            StyledText {
                horizontalAlignment: Text.AlignLeft
                anchors.left: mark.right
                anchors.leftMargin: mark.used ? Theme.spacingS + 2 : 0
                anchors.right: track.visible ? track.left : figure.left
                anchors.rightMargin: Theme.spacingM
                anchors.verticalCenter: parent.verticalCenter
                text: line.text
                textFormat: Text.PlainText
                wrapMode: Text.NoWrap
            }
            Rectangle {
                id: track
                visible: root.barWidth > Theme.fontSizeMedium * 2.5 && line.row.share !== undefined
                anchors.right: figure.left
                anchors.rightMargin: Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, root.barWidth)
                height: 4
                radius: 2
                color: Theme.withAlpha(Theme.surfaceText, Ink.raised)
                Rectangle {
                    anchors.left: parent.left
                    width: parent.width * Math.max(0, Math.min(1, line.row.share ?? 0))
                    height: parent.height
                    radius: 2
                    color: Theme.withAlpha(Theme.surfaceText, 0.88)
                    Behavior on width { Settle {} }
                }
            }
            StyledText {
                id: figure
                anchors.right: change.left
                anchors.verticalCenter: parent.verticalCenter
                width: root.valueWidth
                horizontalAlignment: Text.AlignRight
                text: line.row.value ?? ""
                font.features: ({tnum: 1})
                wrapMode: Text.NoWrap
            }
            Item {
                id: change
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: root.changeWidth
                height: difference.height
                Change { id: difference; anchors.right: parent.right; visible: known && root.showsChange; delta: line.row.delta ?? null; exact: line.row.exact ?? ""; focusPolicy: Qt.NoFocus }
            }
        }
    }
}
