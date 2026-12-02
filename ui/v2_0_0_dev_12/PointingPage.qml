// Shows observed pointing-device availability and last-seen times without management actions.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "DeviceLabels.js" as Labels

ActivityFormScroll {
    id: root
    objectName: "digitalActivityPointing"
    property var controller: null
    property bool live: false
    property string deviceId: ""
    property string token: ""
    property int serial: 0
    property var devices: []
    readonly property var visibleDevices: devices.filter(device => device.kind !== "keyboard" && (!deviceId || device.id === deviceId))
    contentHeight: body.implicitHeight + Theme.spacingM

    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function refresh() {
        if (!live || !controller) return;
        token = "pointing:" + Date.now() + ":" + (++serial);
        controller.requestOperation({operation: "device_catalog", request_token: token}, "pointingActivity");
    }
    function summary(device) {
        const identities = device.identities;
        const timestamps = identities.map(identity => identity.last_seen).filter(Boolean).sort();
        if (identities.some(identity => identity.status === "connected")) return tr("Connected");
        if (timestamps.length) return tr("Last seen %1").arg(Qt.formatDateTime(new Date(timestamps[timestamps.length - 1]), Qt.DefaultLocaleShortDate));
        return tr("No connection observations");
    }

    onLiveChanged: if (live) refresh()
    onControllerChanged: refresh()
    Connections {
        target: root.controller
        function onDevicesChanged() { root.refresh(); }
        function onDeviceSessionChanged() { root.refresh(); }
        function onArchiveChanged() { root.refresh(); }
        function onResultsChanged() {
            const result = root.controller?.results.pointingActivity;
            if (root.live && result?.request_token === root.token) root.devices = result.devices;
        }
    }

    Column {
        id: body
        width: Math.min(root.width, Theme.fontSizeMedium * 59)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.spacingM
        StyledText {
            width: parent.width
            text: root.tr("Pointing activity")
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.Wrap
        }
        StyledText {
            width: parent.width
            visible: root.visibleDevices.length === 0
            text: root.tr("No pointing devices with activity")
            color: Theme.surfaceVariantText
            wrapMode: Text.Wrap
        }
        Repeater {
            model: root.visibleDevices
            DCard {
                id: card
                required property var modelData
                width: body.width
                implicitHeight: observation.implicitHeight + 2 * pad
                Column {
                    id: observation
                    width: parent.width
                    spacing: Theme.spacingXS
                    StyledText {
                        width: parent.width
                        text: card.modelData.name
                        textFormat: Text.PlainText
                        font.weight: Theme.fontWeightMedium
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        width: parent.width
                        text: root.summary(card.modelData)
                        color: Theme.surfaceVariantText
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
