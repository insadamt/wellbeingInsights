// One source of the overview: its total and change on the left, its bars on the shared time axis on the right.
// While a moment is marked, the figures read that moment instead of the total.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "Comparison.js" as Comparison
import "Ink.js" as Ink
import "Mirror.js" as Mirror

T.AbstractButton {
    id: root
    // {id, total, previous, delta, basis, values, ghost, recorded}
    property var track: ({})
    property string iconName: ""
    property string logo: ""
    property var formatValue: value => String(value)
    property string period: "day"
    property int marked: -1
    property int current: -1
    property string ghostName: ""
    property real barsX: width * 0.44
    // Top of the scale; zero draws this row to its own highest bar.
    property real highest: 0
    property bool narrow: false
    readonly property bool reading: marked >= 0
    readonly property var shownValue: reading ? track.values?.[marked] : track.total
    readonly property var shownPast: reading ? track.ghost?.[marked] : track.previous
    // Nothing now and nothing before is a fact, not a comparison.
    readonly property bool fair: Comparison.hasPercent(track.basis, period) && !(track.total === 0 && track.previous === 0)
    readonly property bool missing: shownValue === null || shownValue === undefined
    readonly property bool uneven: !reading && Comparison.mode(track.basis, period) === "uneven"
    readonly property bool compared: Comparison.mode(track.basis, period) !== "none"
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text + ", " + figure.text
    Accessible.description: past.text

    Rectangle {
        x: -Theme.spacingM
        width: parent.width + Theme.spacingM * 2
        height: parent.height
        radius: Theme.cornerRadius * 0.6
        color: Theme.withAlpha(Theme.surfaceText, root.down ? 0.08 : root.hovered || root.visualFocus ? Ink.fill : 0)
        Behavior on color { ColorAnimation { duration: Theme.shorterDuration } }
        FocusRing { visible: root.visualFocus }
    }
    DIcon {
        id: glyph
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        name: root.iconName
        size: Theme.iconSizeMedium
        color: Theme.withAlpha(Theme.surfaceText, 0.8)
        visible: root.logo === ""
    }
    Image { anchors.fill: glyph; visible: root.logo !== ""; source: root.logo; sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectFit; mipmap: true }
    StyledText {
        id: name
        anchors.left: glyph.right
        anchors.leftMargin: Theme.spacingM
        y: root.narrow ? Theme.spacingS : (parent.height - height) / 2
        text: root.text
        wrapMode: Text.NoWrap
    }
    RollingText {
        id: figure
        x: Mirror.place(I18n.isRtl, root.width, root.narrow ? glyph.width + Theme.spacingM : root.barsX - comparison.width - width - Theme.spacingM - Theme.spacingL, width)
        y: root.narrow ? name.y + name.height : (parent.height - height) / 2
        height: implicitHeight
        text: root.missing ? "—" : root.formatValue(root.shownValue)
        value: root.missing ? 0 : root.shownValue
        // Scrubbing changes several figures at once; rolling each of them would only lag behind the pointer.
        animated: !root.reading
        pixelSize: Theme.fontSizeXLarge
        color: Theme.withAlpha(Theme.surfaceText, root.missing ? Ink.tertiary : 1)
    }
    Column {
        id: comparison
        visible: !root.narrow
        x: Mirror.place(I18n.isRtl, root.width, root.barsX - width - Theme.spacingM, width)
        width: Theme.fontSizeMedium * 8.2
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        Change { anchors.left: parent.left; visible: known && !root.reading && root.fair; delta: root.track.delta }
        Caption {
            id: past
            width: parent.width
            readonly property bool known: root.shownPast !== null && root.shownPast !== undefined
            visible: text !== ""
            text: !known ? root.reading || root.missing || !root.compared || root.ghostName === "" ? "" : I18n.trFor("wellbeingInsights", "not recorded")
                : root.reading || !root.fair ? root.formatValue(root.shownPast) + " " + root.ghostName.toLowerCase() : I18n.trFor("wellbeingInsights", "from %1").arg(root.formatValue(root.shownPast))
            font.features: ({tnum: 1})
        }
        Caption { visible: past.known && root.uneven; width: parent.width; text: I18n.trFor("wellbeingInsights", "partly recorded") }
        Caption { visible: past.text !== "" && !past.known; width: parent.width; text: root.ghostName.toLowerCase() }
    }
    Bars {
        x: I18n.isRtl ? 0 : root.barsX
        width: parent.width - root.barsX
        y: Theme.spacingS + 2
        height: parent.height - y
        values: root.track.values ?? []
        ghost: root.track.ghost ?? []
        maximum: root.highest
        highlighted: root.marked
        current: root.current
        widestBar: 20
        rounding: 3
    }
}
