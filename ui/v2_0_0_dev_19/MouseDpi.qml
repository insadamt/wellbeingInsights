// Edits a physical mouse's DPI with a DMS slider and an archive save after dragging.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DCard {
    id: root
    required property var controller
    required property var settings
    required property var selected
    signal hardwareSelected(string identifier)
    property string pending: ""
    property string error: ""
    implicitHeight: inputs.height + pad * 2
    onSelectedChanged: if (!pending) slider.value = selected?.dpi ?? 800

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function save(value) {
        if (!pending && value === selected.dpi) return;
        error = "";
        pending = controller.runAction("pointing_dpi", "", false, {hardware: selected.id, dpi: value});
    }

    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onActionCompleted(operation, result, key) { if (key === root.pending) root.pending = ""; }
        function onActionFailed(operation, message, key) {
            if (key !== root.pending) return;
            root.pending = "";
            root.error = message;
            slider.value = root.selected?.dpi ?? 800;
        }
    }

    Column {
        id: inputs
        width: parent.width
        spacing: Theme.spacingS
        DDropdown {
            visible: root.settings.length > 1
            width: parent.width
            text: root.tr("Mouse")
            optionValues: root.settings.map(item => item.id)
            options: root.settings.map(item => item.name)
            currentValue: root.selected?.id ?? ""
            focusPolicy: Qt.StrongFocus
            onValueChanged: identifier => root.hardwareSelected(identifier)
        }
        StyledText {
            text: root.tr("%1 DPI").arg(slider.value) + (root.selected?.configured === false && slider.value === 800
                ? "  ·  " + root.tr("Default") : "")
            font.weight: Theme.fontWeightMedium
        }
        DSlider {
            id: slider
            objectName: "digitalActivityDpi"
            width: parent.width
            minimum: 100
            maximum: 32000
            step: 50
            value: root.selected?.dpi ?? 800
            Accessible.name: root.tr("Mouse DPI")
            showValue: false
            onSliderValueChanged: value => { if (!isDragging) root.save(value); }
            onSliderDragFinished: value => root.save(value)
        }
        StyledText {
            text: root.error || root.tr("DPI changes recalculate previous mouse distances")
            color: root.error ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.62)
            width: parent.width
            wrapMode: Text.WordWrap
        }
    }
}
