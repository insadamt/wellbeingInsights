// Labelled choice inside a form: the frame of a text field around the native menu, so a form reads as one set.
// Click, Space, Enter or Down opens it. Depends on Field.qml and DMS's DDropdown.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

Field {
    id: root
    // {value, label, icon?, image?}
    property var options: []
    property string value: ""
    property alias menuName: menu.objectName
    signal chosen(string value)
    readOnly: true
    text: options.find(option => option.value === value)?.label ?? ""
    rightAccessoryWidth: Theme.iconSizeMedium
    Accessible.role: Accessible.ComboBox
    Accessible.name: labelText + ": " + text
    function openMenu() { if (enabled) menu.openDropdownMenu(); }
    Keys.onPressed: event => {
        if (![Qt.Key_Down, Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) return;
        openMenu();
        event.accepted = true;
    }
    DIcon {
        anchors.right: parent.right
        anchors.rightMargin: Theme.spacingM
        y: root.containerTop + (root.containerHeight - height) / 2
        name: "expand_more"
        size: Theme.iconSizeMedium
        color: Theme.withAlpha(Theme.surfaceText, Ink.secondary)
        rotation: menu.menuOpen ? 180 : 0
        Behavior on rotation { Settle { quick: true } }
    }
    MouseArea { anchors.fill: parent; enabled: root.enabled; cursorShape: Qt.PointingHandCursor; onClicked: { root.forceActiveFocus(); root.openMenu(); } }
    DDropdown {
        id: menu
        showTrigger: false
        popupAnchorItem: root
        focusReturnTarget: root
        dropdownWidth: root.width
        optionValues: root.options.map(option => option.value)
        options: root.options.map(option => option.label)
        optionIcons: root.options.some(option => option.icon) ? root.options.map(option => option.icon ?? "") : []
        optionImages: root.options.some(option => option.image) ? root.options.map(option => option.image ?? "") : []
        currentValue: root.value
        onValueChanged: value => root.chosen(value)
    }
}
