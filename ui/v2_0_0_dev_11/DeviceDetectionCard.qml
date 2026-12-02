// Presents one catalog connection and its eligible interfaces, using explicit source selection and DMS controls.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Rectangle {
    id: root
    required property var connection
    required property var interfaces
    required property var selection
    required property string transportLabel
    required property string interfaceCountLabel
    property bool busy: false
    property bool expanded: false
    readonly property int selectedCount: interfaces.filter(item => isSelected(item)).length
    readonly property bool fullySelected: selectedCount === interfaces.length
    signal connectionToggled()
    signal interfaceToggled(var item)

    radius: Math.min(8, Theme.cornerRadius)
    color: Theme.withAlpha(Theme.surfaceText, 0.045)
    border.width: Theme.outlineWidth
    border.color: Theme.withAlpha(selectedCount ? Theme.primary : Theme.outline, selectedCount ? 0.55 : 0.28)
    height: body.implicitHeight + (expanded ? Theme.spacingS : 0)

    function isSelected(item) {
        return selection.some(source => source.scope === item.scope && source.source === item.source);
    }
    function interfaceLabel(kind) {
        return I18n.trFor("wellbeingInsights", ({keyboard: "Keyboard interface", mouse: "Pointer interface",
            touchpad: "Touchpad interface"})[kind] ?? "Input interface");
    }
    function hardwareIcon(kind) {
        return ({keyboard: "keyboard", mouse: "mouse", touchpad: "touchpad_mouse"})[kind] ?? "devices_other";
    }
    function focusSelection() {
        selectHardware.forceActiveFocus(Qt.TabFocusReason);
    }

    Column {
        id: body
        width: parent.width
        spacing: Theme.spacingXS
        Row {
            width: parent.width
            DeviceListRow {
                id: selectHardware
                width: Math.max(0, parent.width - expandInterfaces.width - Theme.spacingXS)
                flat: true
                label: root.connection.name
                glyph: root.hardwareIcon(root.connection.suggested_kind)
                subtitle: [root.transportLabel, root.interfaceCountLabel,
                    root.selectedCount > 0 && !root.fullySelected
                        ? I18n.trFor("wellbeingInsights", "%1 selected").arg(root.selectedCount) : ""].filter(Boolean).join(" · ")
                status: root.connection.uncertain && root.connection.status === "connected" ? "unavailable" : root.connection.status
                highlighted: root.selectedCount > 0
                trailingIcon: root.fullySelected ? "check_box" : root.selectedCount ? "indeterminate_check_box" : "check_box_outline_blank"
                Accessible.selected: root.fullySelected
                enabled: !root.busy
                onClicked: root.connectionToggled()
            }
            DActionButton {
                id: expandInterfaces
                anchors.verticalCenter: parent.verticalCenter
                buttonSize: Theme.buttonHeightXS
                iconName: root.expanded ? "expand_less" : "expand_more"
                tooltipText: root.expanded ? I18n.trFor("wellbeingInsights", "Hide interfaces") : I18n.trFor("wellbeingInsights", "Show interfaces")
                Accessible.name: tooltipText + " · " + root.connection.name
                onClicked: root.expanded = !root.expanded
            }
        }
        Rectangle {
            width: Math.max(0, parent.width - 2 * Theme.spacingS)
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.expanded
            height: 1
            color: Theme.withAlpha(Theme.outline, 0.28)
        }
        Repeater {
            model: root.expanded ? root.interfaces : []
            DeviceListRow {
                required property var modelData
                width: Math.max(0, body.width - 2 * Theme.spacingS)
                anchors.horizontalCenter: parent.horizontalCenter
                flat: true
                label: root.interfaceLabel(modelData.kind)
                subtitle: modelData.name
                glyph: root.hardwareIcon(modelData.kind)
                highlighted: root.isSelected(modelData)
                trailingIcon: highlighted ? "check_box" : "check_box_outline_blank"
                Accessible.selected: highlighted
                enabled: !root.busy
                onClicked: root.interfaceToggled(modelData)
            }
        }
    }
}
