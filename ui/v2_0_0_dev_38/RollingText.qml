// A figure whose changed characters roll to their new value, so an update reads as movement and not as a swap.
// Characters are matched from the right: units stay still when a digit is added. Depends on Settle.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets

Item {
    id: root
    property string text: ""
    // Optional measure behind the text; a lower value rolls down instead of up.
    property real value: 0
    property real pixelSize: Theme.fontSizeXXLarge
    property int weight: Theme.fontWeightMedium
    property color color: Theme.surfaceText
    property bool animated: true
    // Small figures line up in columns; a large one reads better with its natural spacing.
    property bool tabular: pixelSize < Theme.fontSizeXXLarge
    property bool falling: false
    property real lastValue: 0
    // Changing the count rebuilds every cell and nothing would roll, so it only grows, with room for longer values.
    property int cells: 0
    onTextChanged: if (text.length > cells) cells = text.length + 2
    readonly property real fit: width > 0 && glyphs.implicitWidth > width ? width / glyphs.implicitWidth : 1
    implicitWidth: glyphs.implicitWidth
    implicitHeight: measure.implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    onValueChanged: { falling = value < lastValue; lastValue = value; }

    StyledText {
        id: measure
        visible: false
        text: "0"
        font.pixelSize: root.pixelSize
        font.weight: root.weight
    }

    component Glyph: StyledText {
        font.pixelSize: root.pixelSize
        font.weight: root.weight
        font.features: ({tnum: root.tabular ? 1 : 0})
        color: root.color
        wrapMode: Text.NoWrap
        elide: Text.ElideNone
        textFormat: Text.PlainText
        Accessible.ignored: true
    }

    Row {
        id: glyphs
        // Digits read left to right in every language.
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true
        layoutDirection: Qt.RightToLeft
        transformOrigin: Item.TopLeft
        scale: root.fit
        y: (root.height - height * root.fit) / 2
        Repeater {
            model: root.cells
            Item {
                id: cell
                required property int index
                readonly property string glyph: index < root.text.length ? root.text.charAt(root.text.length - 1 - index) : ""
                property string shown: glyph
                property string leaving: ""
                property real progress: 1
                width: arriving.implicitWidth
                height: measure.implicitHeight
                clip: roll.running
                onGlyphChanged: {
                    if (glyph === shown) return;
                    roll.stop();
                    leaving = shown;
                    shown = glyph;
                    if (root.animated && root.visible && leaving !== "" && !DCommon.Style.reduceMotion) roll.start();
                    else { progress = 1; leaving = ""; }
                }
                Behavior on width { enabled: root.animated && root.visible; Settle { quick: true } }
                Glyph {
                    id: arriving
                    text: cell.shown
                    y: (root.falling ? -1 : 1) * cell.height * (1 - cell.progress)
                }
                // Only a rolling cell shows two characters, so the second one exists for just that long.
                Loader {
                    active: cell.progress < 1 && cell.leaving !== ""
                    y: (root.falling ? 1 : -1) * cell.height * cell.progress
                    opacity: 1 - cell.progress
                    sourceComponent: Glyph { text: cell.leaving }
                }
                SequentialAnimation {
                    id: roll
                    PropertyAction { target: cell; property: "progress"; value: 0 }
                    PauseAnimation { duration: Math.min(90, cell.index * 18) }
                    Settle { target: cell; property: "progress"; to: 1 }
                    PropertyAction { target: cell; property: "leaving"; value: "" }
                }
            }
        }
    }
}
