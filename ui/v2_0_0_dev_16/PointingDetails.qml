// Shows observed buttons, wheel directions, and persistent DPI for the selected physical mouse.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    property var controller
    property var report
    property bool showsTouchpad: false
    property bool dpiOpen: false
    property string hardware: ""
    readonly property var settings: report?.settings ?? []
    readonly property var selected: settings.find(item => item.id === hardware) ?? settings[0]
    readonly property var buttonCodes: Object.keys(report?.buttons ?? {}).sort((a, b) => Number(a) - Number(b))
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function buttonLabel(code) {
        const name = ({272: "Left", 273: "Right", 274: "Middle", 275: "Side", 276: "Extra",
            277: "Forward", 278: "Back", 279: "Task"})[code];
        return name ? tr(name) : tr("Button %1").arg(code);
    }

    DCard {
        visible: root.buttonCodes.length > 0
        width: parent.width
        implicitHeight: buttons.height + 2 * pad
        Column {
            id: buttons
            width: parent.width
            spacing: Theme.spacingS
            StyledText { text: root.tr("Buttons"); font.weight: Theme.fontWeightMedium }
            Flow {
                width: parent.width
                spacing: Theme.spacingM
                Repeater {
                    model: root.buttonCodes
                    StyledText {
                        required property string modelData
                        text: root.buttonLabel(modelData) + "  ·  " + Number(root.report.buttons[modelData]).toLocaleString(Qt.locale(), "f", 0)
                    }
                }
            }
        }
    }

    DCard {
        visible: root.report?.metrics?.scroll != null
        width: parent.width
        implicitHeight: scrolling.height + 2 * pad
        Column {
            id: scrolling
            width: parent.width
            spacing: Theme.spacingS
            StyledText { text: root.tr("Scroll steps"); font.weight: Theme.fontWeightMedium }
            Flow {
                width: parent.width
                spacing: Theme.spacingM
                Repeater {
                    model: [{id: "up", label: "Up"}, {id: "down", label: "Down"},
                            {id: "left", label: "Left"}, {id: "right", label: "Right"}]
                    StyledText {
                        required property var modelData
                        text: root.tr(modelData.label) + "  ·  " + (root.report?.metrics?.[modelData.id] == null
                            ? root.tr("Unavailable") : Number(root.report.metrics[modelData.id]).toLocaleString(Qt.locale(), "f", 1))
                    }
                }
            }
        }
    }

    StyledText {
        width: parent.width
        visible: root.showsTouchpad
        text: root.tr("Touchpad scroll and contact distance are estimates. Click totals count hardware buttons.")
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    StyledText {
        width: parent.width
        visible: !!root.report?.distance_partial
        text: root.tr("Distance is available for some devices only")
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    DButton {
        visible: root.settings.length > 0
        iconName: "tune"
        text: root.tr("Mouse DPI")
        variant: root.dpiOpen ? "tonal" : "text"
        onClicked: root.dpiOpen = !root.dpiOpen
    }

    Loader {
        width: parent.width
        active: root.dpiOpen && !!root.selected
        sourceComponent: MouseDpi {
            controller: root.controller
            settings: root.settings
            selected: root.selected
            onHardwareSelected: identifier => root.hardware = identifier
        }
    }
}
