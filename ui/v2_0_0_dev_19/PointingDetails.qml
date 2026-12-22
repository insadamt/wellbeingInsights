// Buttons and scrolling of the shown devices: a drawing beside two aligned tables. Pointing at either marks the other.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Measure.js" as Measure
import "Mirror.js" as Mirror

Item {
    id: root
    objectName: "digitalActivityPointingBreakdown"
    property var report: null
    property bool fair: false
    property bool touchpadOnly: false
    property bool showsTouchpad: false
    property string marked: ""
    readonly property real clicks: report?.metrics?.clicks ?? 0
    readonly property var buttons: report?.buttons ?? ({})
    readonly property var codes: Array.from(new Set(["272", "273", ...Object.keys(buttons)])).sort((a, b) => (buttons[b] ?? 0) - (buttons[a] ?? 0) || Number(a) - Number(b))
    readonly property var shares: codes.reduce((all, code) => Object.assign(all, {[code]: clicks > 0 ? (buttons[code] ?? 0) / clicks : 0}), {})
    readonly property var directions: [{id: "up", label: "Up", icon: "arrow_upward"}, {id: "down", label: "Down", icon: "arrow_downward"}, {id: "left", label: "Left", icon: "arrow_back"}, {id: "right", label: "Right", icon: "arrow_forward"}]
    readonly property real furthest: Math.max(1, ...directions.map(item => report?.metrics?.[item.id] ?? 0))
    readonly property bool wide: width >= Theme.fontSizeMedium * 46
    readonly property real drawingWidth: touchpadOnly ? 190 : 118
    readonly property real tablesX: wide ? drawingWidth + Theme.spacingXL * 2 : 0
    implicitHeight: tables.y + tables.implicitHeight
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function buttonName(code) {
        const name = {272: "Left", 273: "Right", 274: "Middle", 275: "Back", 276: "Forward", 277: "Forward", 278: "Back", 279: "Task"}[code];
        return name ? tr(name) : tr("Button %1").arg(code);
    }

    Loader {
        id: drawing
        x: Mirror.place(I18n.isRtl, root.width, root.wide ? 0 : (root.width - width) / 2, width)
        y: root.wide ? Theme.spacingS : 0
        sourceComponent: root.touchpadOnly ? padDrawing : mouseDrawing
        Component { id: mouseDrawing; PointingMouse { shares: root.shares; marked: root.marked; onPointed: code => root.marked = code } }
        Component { id: padDrawing; PointingTrackpad { shares: root.shares; marked: root.marked; onPointed: code => root.marked = code } }
    }
    Grid {
        id: tables
        x: I18n.isRtl ? 0 : root.tablesX
        y: root.wide ? 0 : drawing.height + Theme.spacingL
        width: root.width - root.tablesX
        columns: width >= Theme.fontSizeMedium * 30 ? 2 : 1
        columnSpacing: Theme.spacingXL * 2
        rowSpacing: Theme.spacingXL
        readonly property real cellWidth: (width - (columns - 1) * columnSpacing) / columns
        Column {
            objectName: "digitalActivityPointingButtons"
            width: tables.cellWidth
            spacing: Theme.spacingXS
            SectionTitle { width: parent.width; title: root.tr("Buttons") }
            RankList {
                width: parent.width
                showsChange: root.fair
                marked: root.marked
                onPointed: code => root.marked = code
                rows: root.codes.map(code => ({id: code, label: root.buttonName(code), value: Measure.format(root.buttons[code] ?? 0), share: root.shares[code],
                    delta: Measure.delta(root.report?.button_delta?.[code]), exact: Measure.difference(root.report?.button_delta?.[code])}))
            }
        }
        Column {
            objectName: "digitalActivityPointingScroll"
            width: tables.cellWidth
            spacing: Theme.spacingXS
            visible: root.report?.metrics?.scroll !== null && root.report?.metrics?.scroll !== undefined
            SectionTitle { width: parent.width; title: root.tr("Scrolling"); note: root.showsTouchpad ? root.tr("Touchpad scrolling and distance are estimates.") : "" }
            RankList {
                width: parent.width
                showsChange: root.fair
                rows: root.directions.map(item => ({id: item.id, label: root.tr(item.label), icon: item.icon, value: Measure.format(root.report?.metrics?.[item.id]), share: (root.report?.metrics?.[item.id] ?? 0) / root.furthest,
                    delta: Measure.delta(root.report?.delta?.[item.id]), exact: Measure.difference(root.report?.delta?.[item.id])}))
            }
        }
    }
}
