// Compact filter: shows what the page is narrowed to and opens the native menu. Its outline strengthens while it filters.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import qs.Common
import qs.DCommon.Widgets
import "Ink.js" as Ink

T.Button {
    id: root
    // {value, label, icon?, image?}; the first option is the unfiltered state.
    property var options: []
    property string value: ""
    property string label: ""
    property string iconName: ""
    // A choice such as "sort by" always has a value, so it never counts as filtering.
    property bool filters: true
    property bool searchable: options.length > 8
    property real maximumWidth: Theme.fontSizeMedium * 15
    property alias menuName: menu.objectName
    readonly property var chosenOption: options.find(option => option.value === value) ?? options[0] ?? null
    readonly property bool narrowed: filters && options.length > 0 && value !== options[0].value
    readonly property alias menu: menu
    signal chosen(string value)
    text: chosenOption?.label ?? ""
    // Measured on its own, because the visible text is cut to the width this produces.
    readonly property real chrome: Theme.spacingM * 2 + chevron.width + content.spacing + (glyph.visible ? glyph.width + content.spacing : 0)
    implicitWidth: Math.min(maximumWidth, Math.ceil(measure.implicitWidth) + chrome)
    implicitHeight: Theme.buttonHeightXS + 2
    focusPolicy: Qt.StrongFocus
    Accessible.role: Accessible.ComboBox
    Accessible.name: label ? label + ": " + text : text
    onClicked: menu.openDropdownMenu()
    Keys.onDownPressed: menu.openDropdownMenu()

    background: Rectangle {
        radius: Math.min(height / 2, Theme.cornerRadius)
        color: Theme.withAlpha(Theme.surfaceText, root.down ? 0.12 : root.hovered || menu.menuOpen ? Ink.raised : root.narrowed ? Ink.fill : 0)
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.surfaceText, root.narrowed ? 0.55 : Ink.strongLine * 0.8)
        Behavior on color { ColorAnimation { duration: Theme.shorterDuration } }
        FocusRing { visible: root.visualFocus }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }
    contentItem: Item {
        StyledText { id: measure; visible: false; text: root.text; font.pixelSize: Theme.fontSizeSmall + 1; font.weight: Theme.fontWeightMedium; wrapMode: Text.NoWrap }
        Row {
            id: content
            anchors.centerIn: parent
            spacing: Theme.spacingXS + 1
            DIcon {
                id: glyph
                visible: name !== ""
                anchors.verticalCenter: parent.verticalCenter
                name: root.chosenOption?.icon ?? root.iconName
                size: Theme.iconSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, root.narrowed ? 1 : 0.8)
            }
            StyledText {
                horizontalAlignment: Text.AlignLeft
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, Math.min(Math.ceil(measure.implicitWidth), root.width - root.chrome))
                text: root.text
                font.pixelSize: Theme.fontSizeSmall + 1
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.NoWrap
                textFormat: Text.PlainText
                color: Theme.withAlpha(Theme.surfaceText, root.narrowed ? 1 : 0.88)
            }
            DIcon {
                id: chevron
                anchors.verticalCenter: parent.verticalCenter
                name: "expand_more"
                size: Theme.iconSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, Ink.secondary)
                rotation: menu.menuOpen ? 180 : 0
                Behavior on rotation { Settle { quick: true } }
            }
        }
        DDropdown {
            id: menu
            showTrigger: false
            popupAnchorItem: root
            focusReturnTarget: root
            alignPopupRight: root.x + root.width / 2 > (root.parent?.width ?? 0) / 2
            dropdownWidth: Math.max(root.width, Theme.fontSizeMedium * 13)
            enableFuzzySearch: root.searchable
            optionValues: root.options.map(option => option.value)
            options: root.options.map(option => option.label)
            optionIcons: root.options.some(option => option.icon) ? root.options.map(option => option.icon ?? "") : []
            optionImages: root.options.some(option => option.image) ? root.options.map(option => option.image ?? "") : []
            currentValue: root.value
            onValueChanged: value => root.chosen(value)
        }
    }
}
