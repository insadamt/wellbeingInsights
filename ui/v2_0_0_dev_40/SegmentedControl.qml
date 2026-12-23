// One-of-many switch with a thumb that slides to the choice. One tab stop; arrow keys move the choice.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Ink.js" as Ink

T.Control {
    id: root
    // {value, label, icon?, image?, tip?}
    property var options: []
    property string value: ""
    property real segmentPadding: Theme.spacingM
    property bool fill: false
    readonly property int currentIndex: options.findIndex(option => option.value === value)
    // A repeater reports its count before its items exist, so this waits for the items themselves.
    property int created: 0
    readonly property Item currentSegment: created > currentIndex && currentIndex >= 0 ? segments.itemAt(currentIndex) : null
    readonly property real inset: 3
    signal chosen(string value)
    implicitWidth: row.implicitWidth + inset * 2
    implicitHeight: Theme.buttonHeightXS + 2
    focusPolicy: Qt.StrongFocus
    Accessible.role: Accessible.PageTabList

    function move(direction) {
        const next = currentIndex + (I18n.isRtl ? -direction : direction);
        if (next >= 0 && next < options.length) chosen(options[next].value);
    }
    Keys.onLeftPressed: move(-1)
    Keys.onRightPressed: move(1)

    background: Rectangle {
        radius: Math.min(height / 2, Theme.cornerRadius)
        color: Theme.withAlpha(Theme.surfaceText, Ink.raised)
        FocusRing { visible: root.visualFocus }
    }
    contentItem: Item {
        Rectangle {
            id: thumb
            // Follows an item that may not exist yet on the first frame, so it appears in place and slides afterwards.
            property bool placed: false
            visible: root.currentSegment !== null
            x: root.inset + (root.currentSegment?.x ?? 0)
            y: root.inset
            width: root.currentSegment?.width ?? 0
            height: parent.height - root.inset * 2
            radius: Math.max(0, Math.min(height / 2, Theme.cornerRadius - root.inset))
            color: Theme.primary
            onWidthChanged: if (width > 0 && !placed) Qt.callLater(() => { thumb.placed = true; })
            Behavior on x { enabled: thumb.placed && root.visible && !DCommon.Style.reduceMotion; Settle {} }
            Behavior on width { enabled: thumb.placed && root.visible && !DCommon.Style.reduceMotion; Settle {} }
        }
        Row {
            id: row
            x: root.inset
            y: root.inset
            height: parent.height - root.inset * 2
            Repeater {
                id: segments
                model: root.options
                onItemAdded: root.created++
                onItemRemoved: root.created--
                Item {
                    id: segment
                    required property var modelData
                    required property int index
                    readonly property bool chosen: root.currentIndex === index
                    readonly property bool iconOnly: (modelData.label ?? "") === ""
                    objectName: modelData.objectName ?? ""
                    implicitWidth: content.implicitWidth + root.segmentPadding * 2
                    width: root.fill ? (root.width - root.inset * 2) / root.options.length : implicitWidth
                    height: row.height
                    Accessible.role: Accessible.PageTab
                    Accessible.name: modelData.label || modelData.tip || ""
                    Accessible.selected: chosen
                    Accessible.onPressAction: root.chosen(modelData.value)
                    Rectangle {
                        anchors.fill: parent
                        radius: thumb.radius
                        visible: hover.containsMouse && !segment.chosen
                        color: Theme.withAlpha(Theme.surfaceText, Ink.hover)
                    }
                    Row {
                        id: content
                        anchors.centerIn: parent
                        spacing: Theme.spacingXS
                        DIcon {
                            visible: (segment.modelData.icon ?? "") !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            name: segment.modelData.icon ?? ""
                            size: Theme.iconSizeSmall
                            color: label.color
                        }
                        Image {
                            visible: source.toString() !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            width: Theme.iconSizeSmall
                            height: width
                            source: segment.modelData.image ?? ""
                            sourceSize: Qt.size(width * 2, height * 2)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                        }
                        StyledText {
                            id: label
                            visible: !segment.iconOnly
                            anchors.verticalCenter: parent.verticalCenter
                            text: segment.modelData.label ?? ""
                            font.pixelSize: Theme.fontSizeSmall + 1
                            font.weight: Theme.fontWeightMedium
                            wrapMode: Text.NoWrap
                            color: segment.chosen ? Theme.onPrimary : Theme.withAlpha(Theme.surfaceText, hover.containsMouse ? 1 : 0.8)
                            Behavior on color { enabled: !DCommon.Style.reduceMotion; ColorAnimation { duration: Theme.shortDuration } }
                        }
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { hint.stop(); root.chosen(segment.modelData.value); }
                        onContainsMouseChanged: {
                            hint.stop();
                            tip.hide();
                            if (containsMouse && segment.modelData.tip) { hint.segment = segment; hint.restart(); }
                        }
                    }
                }
            }
        }
        DTooltipV2 { id: tip }
        // The labels speak for themselves; the shortcut only appears to a pointer that rests.
        Timer {
            id: hint
            property Item segment: null
            interval: 700
            onTriggered: tip.show(segment.modelData.tip, segment, 0, 0, "bottom")
        }
    }
}
