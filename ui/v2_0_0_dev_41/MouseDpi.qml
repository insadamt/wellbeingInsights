// Sheet that sets a mouse's DPI. The archive keeps raw counts, so a new value corrects past distances too.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Sheet {
    id: root
    objectName: "digitalActivityDpiSheet"
    property var controller: null
    // {id, name, dpi, configured}
    property var mice: []
    property string chosen: ""
    property string pending: ""
    property int dpi: 800
    readonly property var mouse: mice.find(item => item.id === chosen) ?? mice[0] ?? null
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    title: tr("Mouse DPI")
    busy: pending !== ""
    primaryEnabled: mouse !== null && dpi !== mouse.dpi
    hint: tr("Unchanged")
    onAboutToShow: { error = ""; pending = ""; dpi = mouse?.dpi ?? 800; }
    onMouseChanged: if (pending === "") dpi = mouse?.dpi ?? 800
    onAccepted: { error = ""; pending = controller.runAction("pointing_dpi", "", false, {hardware: mouse.id, dpi: dpi}); }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onActionCompleted(operation, result, key) { if (key === root.pending) { root.pending = ""; root.close(); } }
        function onActionFailed(operation, message, key) { if (key === root.pending) { root.pending = ""; root.error = message; } }
    }

    FilterMenu {
        visible: root.mice.length > 1
        label: root.tr("Mouse")
        filters: false
        maximumWidth: parent.width
        options: root.mice.map(item => ({value: item.id, label: item.name}))
        value: root.mouse?.id ?? ""
        onChosen: value => root.chosen = value
    }
    StyledText { visible: root.mice.length === 1; text: root.mouse?.name ?? ""; font.weight: Theme.fontWeightMedium }
    Row {
        spacing: Theme.spacingS
        RollingText { text: root.dpi.toLocaleString(Qt.locale(), "f", 0); value: root.dpi; pixelSize: Theme.fontSizeDisplay }
        Caption { anchors.bottom: parent.bottom; anchors.bottomMargin: Theme.spacingS; text: "DPI" }
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingXS
        Repeater {
            model: [400, 800, 1200, 1600, 2400, 3200]
            DButton {
                required property int modelData
                buttonHeight: Theme.buttonHeightXS
                minimumWidth: 0
                variant: root.dpi === modelData ? "filled" : "tonal"
                text: String(modelData)
                onClicked: root.dpi = modelData
            }
        }
    }
    DSlider {
        objectName: "digitalActivityDpi"
        width: parent.width
        minimum: 100
        maximum: 12000
        step: 50
        value: Math.min(12000, root.dpi)
        showValue: false
        Accessible.name: root.tr("Mouse DPI")
        onSliderValueChanged: value => root.dpi = value
    }
    Caption { width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 3; text: root.tr("Past distances are recalculated with the new value.") }
}
