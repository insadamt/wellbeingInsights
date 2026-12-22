// Direction and size of a change: green for less, red for more. Hover or focus shows the exact difference.
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "Comparison.js" as Comparison
import "Tone.js" as Tone

T.Control {
    id: root
    objectName: "digitalActivityChange"
    // {seconds, percent}; seconds is the difference in the metric's own unit.
    property var delta: null
    property string exact: ""
    property real pixelSize: Theme.fontSizeSmall
    // A table column says "new" where there was nothing before; elsewhere that is left out.
    property bool namesNew: false
    readonly property bool fresh: namesNew && !known && (delta?.seconds ?? 0) > 0
    readonly property bool known: delta?.percent !== null && delta?.percent !== undefined
    readonly property bool still: known && Math.abs(delta.percent) < 0.05
    readonly property color ink: still || fresh ? Theme.withAlpha(Theme.surfaceText, 0.64) : (delta?.seconds ?? 0) < 0 ? Tone.decrease(Theme) : Tone.increase(Theme)
    readonly property string label: fresh ? I18n.trFor("wellbeingInsights", "new") : still ? I18n.trFor("wellbeingInsights", "same") : Comparison.changeSize(delta, Qt.locale())
    readonly property bool explaining: (known || fresh) && exact !== "" && (hovered || visualFocus)
    visible: known || fresh
    implicitWidth: known || fresh ? body.implicitWidth : 0
    implicitHeight: body.implicitHeight
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.role: Accessible.StaticText
    Accessible.name: fresh ? label : known ? ((delta.seconds ?? 0) < 0 ? "−" : "+") + label : ""
    Accessible.description: exact
    onExplainingChanged: explaining ? tip.show(exact, root, 0, 0, "top") : tip.hide()
    contentItem: Item {
        Row {
            id: body
            spacing: 1
            DIcon {
                visible: !root.still && !root.fresh
                anchors.verticalCenter: parent.verticalCenter
                name: (root.delta?.seconds ?? 0) < 0 ? "arrow_downward" : "arrow_upward"
                size: root.pixelSize + 1
                weight: 600
                color: root.ink
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.label
                color: root.ink
                font.pixelSize: root.pixelSize
                font.weight: Theme.fontWeightMedium
                font.features: ({tnum: 1})
                wrapMode: Text.NoWrap
            }
        }
        FocusRing { visible: root.visualFocus; radius: 4 }
        DTooltipV2 { id: tip }
    }
}
