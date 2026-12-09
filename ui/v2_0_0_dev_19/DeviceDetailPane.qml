// Device summary, linked identities and management; activity and mutation flows belong to the hub.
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
    signal editRequested()
    signal activityRequested()
    signal mergeRequested()
    signal deleteRequested()
    signal separateRequested(var identity)

    readonly property var identities: device?.identities ?? []
    readonly property var transports: Labels.transports(device)
    readonly property bool compact: width < 420
    readonly property color panel: Qt.tint(Theme.surface, Theme.withAlpha(Theme.surfaceText, 0.085))
    readonly property color tile: Theme.withAlpha(Theme.surfaceText, 0.10)
    readonly property color divider: Theme.withAlpha(Theme.surfaceText, 0.15)
    spacing: compact ? Theme.spacingM : Math.max(16, Theme.spacingM)
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function count(value) { return value.toLocaleString(Qt.locale(), "f", 0); }

    DCard {
        objectName: "digitalActivityDeviceHero"
        width: parent.width
        pad: root.compact ? 12 : 18
        color: root.panel
        border.width: 0
        radius: 18
        implicitHeight: summary.implicitHeight + 2 * pad
        Column {
            id: summary
            width: parent.width
            spacing: root.compact ? Theme.spacingM : 21
            RowLayout {
                objectName: "digitalActivityDeviceDetailHeader"
                width: parent.width
                spacing: Theme.spacingM
                Rectangle {
                    Layout.preferredWidth: root.compact ? 48 : 70
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: root.compact ? 13 : 17
                    color: root.tile
                    DIcon {
                        anchors.centerIn: parent
                        name: Labels.icon(root.device?.kind)
                        size: root.compact ? 24 : 31
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXS
                    StyledText {
                        Layout.fillWidth: true
                        text: root.device?.name ?? ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: root.compact ? 21 : 30
                        font.weight: Font.Bold
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.tr(Labels.kind(root.device?.kind))
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        wrapMode: Text.Wrap
                    }
                }
                DActionButton {
                    objectName: "digitalActivityDeviceDetailsEdit"
                    iconName: "edit"
                    tooltipText: root.tr("Edit device")
                    Accessible.name: tooltipText
                    buttonSize: 38
                    radius: 19
                    backgroundColor: root.tile
                    enabled: !root.busy
                    onClicked: root.editRequested()
                }
            }
            Rectangle { width: parent.width; height: 1; color: root.divider }
            GridLayout {
                id: statistics
                objectName: "digitalActivityDeviceSummaryStats"
                width: parent.width
                columns: width >= 250 ? 2 : 1
                columnSpacing: Theme.spacingL
                rowSpacing: Theme.spacingM
                readonly property real panelWidth: (width - (columns - 1) * columnSpacing) / columns
                Column {
                    Layout.preferredWidth: statistics.panelWidth
                    Layout.maximumWidth: statistics.panelWidth
                    Layout.alignment: Qt.AlignTop
                    spacing: Theme.spacingS
                    StyledText {
                        width: parent.width
                        text: root.tr("Connection")
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        wrapMode: Text.Wrap
                    }
                    Flow {
                        width: parent.width
                        spacing: Theme.spacingS
                        Repeater {
                            model: root.transports.length ? root.transports : ["unknown"]
                            Row {
                                required property string modelData
                                spacing: Theme.spacingXS
                                DIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: Labels.transportIcon(parent.modelData)
                                    size: Theme.iconSizeSmall
                                }
                                StyledText { text: root.tr(Labels.transport(parent.modelData)); font.pixelSize: Theme.fontSizeSmall }
                            }
                        }
                    }
                }
                Column {
                    Layout.preferredWidth: statistics.panelWidth
                    Layout.maximumWidth: statistics.panelWidth
                    Layout.alignment: Qt.AlignTop
                    spacing: Theme.spacingXS
                    StyledText {
                        width: parent.width
                        text: root.tr("Linked identities")
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        objectName: "digitalActivityDeviceIdentityCount"
                        text: root.count(root.identities.length)
                        font.pixelSize: 24
                        font.weight: Font.Bold
                    }
                }
            }
            DButton {
                objectName: "digitalActivityDeviceDetailsActivity"
                width: parent.width
                variant: "text"
                backgroundColor: Theme.withAlpha(Theme.surfaceText, 0.065)
                iconName: "query_stats"
                text: root.tr("View activity")
                buttonHeight: 40
                enabled: !root.busy
                onClicked: root.activityRequested()
            }
        }
        Rectangle {
            x: Math.round(summary.x + statistics.x + statistics.width / 2)
            y: summary.y + statistics.y + Theme.spacingXS
            width: 1
            height: Math.max(0, statistics.height - 2 * Theme.spacingXS)
            visible: statistics.columns === 2
            color: root.divider
            z: 1
        }
    }

    RowLayout {
        width: parent.width
        spacing: Theme.spacingS
        StyledText {
            Layout.fillWidth: true
            text: root.tr("Linked identities")
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.Wrap
        }
        DButton {
            objectName: "digitalActivityDeviceDetailsMerge"
            Layout.maximumWidth: root.width * 0.55
            variant: "outlined"
            iconName: "merge"
            text: root.tr("Merge devices")
            wrapText: true
            buttonHeight: Theme.buttonHeightXS
            enabled: !root.busy && root.canMerge
            onClicked: root.mergeRequested()
        }
    }
    DCard {
        objectName: "digitalActivityLinkedIdentities"
        width: parent.width
        pad: root.compact ? 10 : 13
        color: root.panel
        border.width: 0
        radius: 16
        implicitHeight: linkedRows.implicitHeight + 2 * pad
        Column {
            id: linkedRows
            width: parent.width
            spacing: Theme.spacingS
            Repeater {
                model: root.identities
                Column {
                    id: item
                    required property int index
                    required property var modelData
                    width: linkedRows.width
                    spacing: Theme.spacingS
                    Rectangle {
                        width: parent.width
                        height: 1
                        visible: item.index > 0
                        color: root.divider
                    }
                    RowLayout {
                        id: linked
                        objectName: "digitalActivityLinkedIdentity"
                        width: parent.width
                        height: Math.max(root.compact ? 50 : 62, implicitHeight)
                        spacing: Theme.spacingS
                        Rectangle {
                            Layout.preferredWidth: root.compact ? 35 : 44
                            Layout.preferredHeight: Layout.preferredWidth
                            radius: 9
                            color: root.tile
                            DIcon {
                                anchors.centerIn: parent
                                name: Labels.icon(item.modelData.kind ?? root.device?.kind)
                                size: Theme.iconSizeMedium
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Theme.spacingXS
                            StyledText {
                                Layout.fillWidth: true
                                text: item.modelData.name
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spacingXS
                                DIcon {
                                    name: Labels.transportIcon(item.modelData.transport)
                                    size: 13
                                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: item.modelData.transport === "unknown" ? root.tr("Unknown connection")
                                        : root.tr(Labels.transport(item.modelData.transport))
                                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                                    font.pixelSize: Theme.fontSizeSmall
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                        DActionButton {
                            visible: root.identities.length > 1
                            objectName: "digitalActivitySeparateIdentity"
                            iconName: "link_off"
                            tooltipText: root.tr("Separate %1").arg(item.modelData.name)
                            Accessible.name: tooltipText
                            enabled: !root.busy
                            onClicked: root.separateRequested(item.modelData)
                        }
                    }
                }
            }
        }
    }
    Column {
        width: parent.width
        spacing: Theme.spacingS
        StyledText {
            text: root.tr("Management")
            font.weight: Theme.fontWeightMedium
        }
        DButton {
            objectName: "digitalActivityDeviceDetailsDelete"
            width: parent.width
            variant: "text"
            backgroundColor: root.panel
            radius: 13
            buttonHeight: Math.max(root.compact ? 62 : 70, management.implicitHeight + 2 * Theme.spacingS)
            Accessible.name: root.tr("Remove device")
            Accessible.description: root.tr("Stop tracking this device")
            enabled: !root.busy
            onClicked: root.deleteRequested()
            RowLayout {
                id: management
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Theme.spacingM
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingM
                DIcon { name: "delete_outline"; size: Theme.iconSizeMedium; color: Theme.error }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXS
                    StyledText {
                        Layout.fillWidth: true
                        text: root.tr("Remove device")
                        color: Theme.error
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.tr("Stop tracking this device")
                        color: Theme.withAlpha(Theme.surfaceText, 0.62)
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }
                }
                DIcon { name: I18n.isRtl ? "chevron_left" : "chevron_right"; size: Theme.iconSizeSmall; color: Theme.withAlpha(Theme.surfaceText, 0.62) }
            }
        }
    }
}
