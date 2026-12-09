// Displays one saved device as a compact native DMS action row in browsing and merge selection.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels

DButton {
    id: root
    required property var device
    property bool libraryCard: false
    readonly property real glyphWidth: libraryCard ? (width < 350 ? 38 : 46) : Theme.iconSizeMedium
    property bool mergePrimary: false
    readonly property bool showPresence: libraryCard && !mergePrimary && !selecting
    readonly property string presence: {
        const identities = device.identities;
        if (identities.some(identity => identity.status === "connected")) return "connected";
        if (identities.length && identities.every(identity => identity.status === "disconnected")) return "disconnected";
        return "unavailable";
    }
    readonly property string presenceLabel: I18n.trFor("wellbeingInsights",
        presence === "connected" ? "Connected" : presence === "disconnected" ? "Disconnected" : "Status unavailable")
    property bool selecting: false
    readonly property real indicatorSize: selecting ? 20 : Theme.iconSizeSmall
    property bool checkedForMerge: false
    readonly property var transports: Labels.transports(device)
    readonly property string kindLabel: I18n.trFor("wellbeingInsights", Labels.kind(device.kind))
    readonly property string connectionLabel: transports.map(value => I18n.trFor("wellbeingInsights", Labels.transport(value))).join(", ")
    buttonHeight: libraryCard ? Math.max(width < 350 ? 64 : 76, content.implicitHeight + 2 * Theme.spacingS)
        : Math.max(Theme.iconSizeMedium + Theme.spacingM * 2, content.implicitHeight + Theme.spacingS * 2)
    radius: libraryCard ? 13 : Math.min(Theme.cornerRadius, 8)
    variant: checkedForMerge ? "tonal" : "text"
    backgroundColor: checkedForMerge ? Theme.secondaryContainer : libraryCard ? Qt.tint(Theme.surface, Theme.withAlpha(Theme.surfaceText, mergePrimary ? 0.14 : 0.085)) : Theme.surfaceContainerHigh
    border.width: libraryCard && !checkedForMerge ? 0 : Theme.outlineWidth
    border.color: Theme.withAlpha(checkedForMerge ? Theme.primary : Theme.outline, checkedForMerge ? 0.55 : 0.28)
    Accessible.name: [device.name, kindLabel, connectionLabel, showPresence ? presenceLabel : ""].filter(Boolean).join(", ")
    Accessible.role: mergePrimary ? Accessible.StaticText : selecting ? Accessible.CheckBox : Accessible.Button
    Accessible.checkable: selecting
    Accessible.checked: checkedForMerge

    Row {
        id: content
        x: root.libraryCard ? Math.max(12, Theme.spacingM) : Theme.spacingM
        width: Math.max(0, root.width - 2 * x)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacingS
        Rectangle {
            width: root.glyphWidth
            height: width
            radius: root.libraryCard ? 12 : 0
            color: root.libraryCard ? Theme.withAlpha(Theme.surfaceText, 0.10) : "transparent"
            anchors.verticalCenter: parent.verticalCenter
            DIcon {
                anchors.centerIn: parent
                name: Labels.icon(root.device.kind)
                size: root.libraryCard ? 23 : Theme.iconSizeMedium
            }
        }
        Column {
            width: Math.max(0, content.width - root.indicatorSize - root.glyphWidth - 2 * content.spacing
                - (!root.libraryCard && icons.visible ? icons.width + content.spacing : 0))
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXS
            StyledText {
                width: parent.width
                text: root.device.name
                textFormat: Text.PlainText
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
            }
            Flow {
                width: parent.width
                spacing: Theme.spacingXS
                visible: root.libraryCard && !root.mergePrimary
                Row {
                    id: presenceIndicator
                    objectName: "digitalActivityDevicePresence"
                    visible: root.showPresence
                    width: Math.min(statusLabel.implicitWidth + 6 + spacing, parent.width)
                    spacing: 4
                    Rectangle {
                        width: 6
                        height: width
                        radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.presence === "connected" ? Theme.primary : Theme.outline
                    }
                    StyledText {
                        id: statusLabel
                        width: Math.min(implicitWidth, Math.max(0, presenceIndicator.width - 6 - presenceIndicator.spacing))
                        text: root.presenceLabel
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        elide: Text.ElideRight
                    }
                }
                Repeater {
                    model: root.libraryCard ? root.transports : []
                    Row {
                        required property string modelData
                        spacing: 3
                        DIcon {
                            name: Labels.transportIcon(parent.modelData)
                            size: 13
                            color: Theme.withAlpha(Theme.surfaceText, 0.62)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        StyledText {
                            text: I18n.trFor("wellbeingInsights", Labels.transport(parent.modelData))
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        }
                    }
                }
                StyledText {
                    visible: root.device.identities.length > 1
                    text: "· " + I18n.trFor("wellbeingInsights", "%1 linked").arg(root.device.identities.length)
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                }
            }
            StyledText {
                visible: root.mergePrimary
                width: parent.width
                text: root.device.identities.length === 1 ? I18n.trFor("wellbeingInsights", "1 linked identity")
                    : I18n.trFor("wellbeingInsights", "%1 linked identities").arg(root.device.identities.length)
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                elide: Text.ElideRight
            }
            StyledText {
                visible: !root.libraryCard
                width: parent.width
                text: root.kindLabel
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
                elide: Text.ElideRight
            }
        }
        Row {
            id: icons
            visible: !root.libraryCard && root.transports.length > 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingXS
            Repeater {
                model: root.transports
                DIcon {
                    required property string modelData
                    name: Labels.transportIcon(modelData)
                    size: Theme.iconSizeSmall
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                }
            }
        }
        Rectangle {
            visible: root.selecting
            anchors.verticalCenter: parent.verticalCenter
            width: root.indicatorSize
            height: width
            radius: 6
            color: root.checkedForMerge ? Theme.primary : "transparent"
            border.width: 1
            border.color: root.checkedForMerge ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.48)
            DIcon {
                visible: root.checkedForMerge
                anchors.centerIn: parent
                name: "check"
                size: 15
                color: Theme.onPrimary
            }
        }
        DIcon {
            visible: !root.selecting
            anchors.verticalCenter: parent.verticalCenter
            name: root.mergePrimary ? "lock" : I18n.isRtl ? "chevron_left" : "chevron_right"
            size: Theme.iconSizeSmall
            color: Theme.withAlpha(Theme.surfaceText, 0.62)
        }
    }
}
