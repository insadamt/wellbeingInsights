// Presents a saved device and its linked identities, with management separate from activity reports.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels

Column {
    id: root
    required property var device
    property bool busy: false
    property bool canMerge: false
    signal deleteRequested()
    signal editRequested()
    signal activityRequested()
    signal mergeRequested()
    signal separateRequested(var identity)
    spacing: Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }

    RowLayout {
        objectName: "digitalActivityDeviceDetailHeader"
        width: parent.width
        spacing: Theme.spacingS
        DIcon { name: Labels.icon(root.device.kind); size: Theme.iconSizeLarge }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingXS
            StyledText {
                Layout.fillWidth: true
                text: root.device.name
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
            }
            StyledText {
                Layout.fillWidth: true
                text: root.tr(Labels.kind(root.device.kind))
                color: Theme.surfaceVariantText
                wrapMode: Text.Wrap
            }
        }
    }
    Flow {
        width: parent.width
        spacing: Theme.spacingS
        DButton {
            objectName: "digitalActivityDeviceDetailsEdit"
            maximumWidth: parent.width
            wrapText: true
            iconName: "edit"
            text: root.tr("Edit")
            variant: "tonal"
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy
            onClicked: root.editRequested()
        }
        DButton {
            objectName: "digitalActivityDeviceDetailsActivity"
            maximumWidth: parent.width
            wrapText: true
            iconName: "query_stats"
            text: root.tr("View activity")
            variant: "tonal"
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy
            onClicked: root.activityRequested()
        }
        DButton {
            maximumWidth: parent.width
            wrapText: true
            iconName: "merge"
            text: root.tr("Merge devices")
            variant: "text"
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy && root.canMerge
            objectName: "digitalActivityDeviceDetailsMerge"
            onClicked: root.mergeRequested()
        }
        DButton {
            objectName: "digitalActivityDeviceDetailsDelete"
            maximumWidth: parent.width
            iconName: "delete_outline"
            text: root.tr("Delete device")
            variant: "text"
            danger: true
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy
            onClicked: root.deleteRequested()
        }
    }
    DCard {
        objectName: "digitalActivityLinkedIdentities"
        width: parent.width
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.outline, 0.28)
        implicitHeight: identities.implicitHeight + 2 * pad

        Column {
            id: identities
            width: parent.width
            spacing: Theme.spacingS
            StyledText {
                text: root.tr("Linked identities")
                font.weight: Theme.fontWeightMedium
            }
            Repeater {
                model: root.device.identities
                RowLayout {
                    id: linked
                    required property var modelData
                    objectName: "digitalActivityLinkedIdentity"
                    width: identities.width
                    spacing: Theme.spacingS
                    DIcon { name: Labels.transportIcon(linked.modelData.transport); size: Theme.iconSizeSmall }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spacingXS
                        StyledText {
                            Layout.fillWidth: true
                            text: root.tr(Labels.transport(linked.modelData.transport))
                            elide: Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: linked.modelData.name
                            textFormat: Text.PlainText
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.Wrap
                        }
                    }
                    DActionButton {
                        visible: root.device.identities.length > 1
                        objectName: "digitalActivitySeparateIdentity"
                        iconName: "call_split"
                        tooltipText: root.tr("Separate %1").arg(root.tr(Labels.transport(linked.modelData.transport)))
                        Accessible.name: tooltipText
                        enabled: !root.busy
                        onClicked: root.separateRequested(linked.modelData)
                    }
                }
            }
        }
    }
}
