// Centered switch for the four primary areas; keeps Settings separate at the edge.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets

Item {
    id: root
    property string area: "wellbeing"
    signal areaRequested(string area)
    readonly property var areas: [
        {area: "wellbeing", name: "digitalActivityWellbeingTab", icon: "digital_wellbeing", label: wellbeingLabel},
        {area: "devices", name: "digitalActivityDevicesTab", icon: "devices", label: devicesLabel},
        {area: "network", name: "digitalActivityNetworkTab", icon: "wifi", label: networkLabel},
        {area: "ai", name: "digitalActivityAiTab", icon: "smart_toy", label: aiLabel}
    ]
    implicitHeight: Math.max(tabs.height, settings.height)
    readonly property real segmentHeight: Theme.buttonHeightXS
    readonly property real segmentPadding: Theme.spacingS + 2
    readonly property real segmentIconSize: Theme.iconSizeSmall
    readonly property real segmentChrome: segmentIconSize + Theme.spacingXS + 2 * segmentPadding
    // Segments take their label's width, so a short label does not widen the whole bar.
    readonly property real idealWidth: areas.reduce((sum, entry) => sum + Math.ceil(entry.label.implicitWidth) + segmentChrome, 0)
        + (areas.length + 1) * Theme.spacingXS
    readonly property real edgeReserve: settings.width + Theme.spacingM
    readonly property bool iconOnly: root.width - 2 * edgeReserve + 0.5 < idealWidth

    component Label: StyledText { visible: false; font.pixelSize: Theme.fontSizeMedium; font.weight: Theme.fontWeightMedium }
    Label { id: wellbeingLabel; text: I18n.trFor("wellbeingInsights", "Wellbeing") }
    Label { id: devicesLabel; text: I18n.trFor("wellbeingInsights", "Devices") }
    Label { id: networkLabel; text: I18n.trFor("wellbeingInsights", "Network") }
    Label { id: aiLabel; text: I18n.trFor("wellbeingInsights", "AI") }

    function focusNeighbour(index, step) {
        const forward = I18n.isRtl ? -step : step;
        buttons.itemAt((index + forward + areas.length) % areas.length)?.forceActiveFocus();
    }

    Rectangle {
        id: tabs
        objectName: "digitalActivityPrimaryNavigation"
        anchors.centerIn: parent
        width: Math.max(0, Math.min(root.idealWidth, root.width - 2 * root.edgeReserve))
        height: root.segmentHeight + Theme.spacingXS * 2
        radius: Math.min(Theme.cornerRadius, 10)
        color: Theme.withAlpha(Theme.surfaceText, 0.075)
        Accessible.role: Accessible.PageTabList

        Rectangle {
            id: indicator
            objectName: "digitalActivityTabIndicator"
            readonly property int selected: root.areas.findIndex(entry => entry.area === root.area)
            readonly property Item tab: selected >= 0 && buttons.count > selected ? buttons.itemAt(selected) : null
            visible: !!tab
            x: segments.x + (tab?.x ?? 0)
            y: segments.y
            width: tab?.width ?? 0
            height: root.segmentHeight
            radius: Math.max(0, tabs.radius - Theme.spacingXS)
            color: Theme.withAlpha(Theme.primary, 0.16)
            border.width: Theme.outlineWidth
            border.color: Theme.withAlpha(Theme.primary, 0.28)
            readonly property bool canSlide: visible && !DCommon.Style.reduceMotion
            Behavior on x {
                enabled: indicator.canSlide
                NumberAnimation { duration: Theme.mediumDuration; easing.type: Easing.OutCubic }
            }
            Behavior on width {
                enabled: indicator.canSlide
                NumberAnimation { duration: Theme.mediumDuration; easing.type: Easing.OutCubic }
            }
        }

        Row {
            id: segments
            anchors.fill: parent
            anchors.margins: Theme.spacingXS
            spacing: Theme.spacingXS
            layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight

            Repeater {
                id: buttons
                model: root.areas
                DButton {
                    id: segment
                    required property var modelData
                    required property int index
                    readonly property bool selected: root.area === modelData.area
                    objectName: modelData.name
                    width: root.iconOnly ? Math.max(0, (segments.width - (root.areas.length - 1) * segments.spacing) / root.areas.length)
                        : Math.ceil(modelData.label.implicitWidth) + root.segmentChrome
                    buttonHeight: root.segmentHeight
                    iconSize: root.segmentIconSize
                    horizontalPadding: root.segmentPadding
                    radius: Math.max(0, tabs.radius - Theme.spacingXS)
                    iconName: modelData.icon
                    text: root.iconOnly ? "" : modelData.label.text
                    variant: "text"
                    backgroundColor: "transparent"
                    textColor: selected ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.62)
                    tooltipText: root.iconOnly ? modelData.label.text : ""
                    Accessible.role: Accessible.PageTab
                    Accessible.name: modelData.label.text
                    Accessible.selected: selected
                    Keys.onRightPressed: root.focusNeighbour(index, 1)
                    Keys.onLeftPressed: root.focusNeighbour(index, -1)
                    onClicked: root.areaRequested(modelData.area)
                }
            }
        }
    }

    DActionButton {
        id: settings
        objectName: "digitalActivitySettingsGear"
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        iconName: "settings"
        iconFilled: root.area === "settings"
        backgroundColor: root.area === "settings" ? Theme.secondaryContainer : "transparent"
        tooltipText: I18n.trFor("wellbeingInsights", "Settings")
        Accessible.name: tooltipText
        Accessible.selected: root.area === "settings"
        onClicked: root.areaRequested("settings")
    }
}
