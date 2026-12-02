// Shows connection timing and the USB transport setting using the device catalog and DMS controls.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Column {
    id: root
    required property var connection
    property bool busy: false
    signal transportChanged(string mode)
    width: parent?.width ?? 0
    spacing: Theme.spacingXS

    function timeLabel(value) {
        return value ? new Date(value).toLocaleString(Qt.locale(), Locale.ShortFormat) : I18n.trFor("wellbeingInsights", "Unknown");
    }
    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        text: root.connection.name + " · " + root.connection.transport + " · "
            + I18n.trFor("wellbeingInsights", ({connected: "Connected", disconnected: "Disconnected", unavailable: "Status unavailable"})[root.connection.status])
    }
    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        text: root.connection.status === "connected"
            ? I18n.trFor("wellbeingInsights", root.connection.uncertain ? "Detected since %1" : "Connected since %1").arg(root.timeLabel(root.connection.detected_since))
            : I18n.trFor("wellbeingInsights", "Last connected %1").arg(root.timeLabel(root.connection.last_connected))
    }
    StyledText {
        width: parent.width
        visible: root.connection.transport === "dongle"
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        text: I18n.trFor("wellbeingInsights", "Receiver connection available; peripheral power status unavailable")
    }
    DDropdown {
        width: parent.width
        visible: ["usb", "dongle"].includes(root.connection.transport)
        enabled: !root.busy
        Accessible.name: I18n.trFor("wellbeingInsights", "Connection type")
        options: ["Use detected connection type", "USB cable", "2.4 GHz receiver"].map(label => I18n.trFor("wellbeingInsights", label))
        optionValues: ["auto", "usb", "dongle"]
        currentValue: root.connection.user_transport || "auto"
        onValueChanged: value => root.transportChanged(value === "auto" ? "" : value)
    }
}
