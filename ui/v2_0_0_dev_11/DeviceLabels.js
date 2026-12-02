// Maps catalog types and transports to the labels and DMS icons used by device rows.
.pragma library

function kind(value) {
    return ({keyboard: "Keyboard", mouse: "Mouse", touchpad: "Touchpad"})[value] ?? "Device";
}

function icon(value) {
    return ({keyboard: "keyboard", mouse: "mouse", touchpad: "touchpad_mouse"})[value] ?? "devices_other";
}

function transport(value) {
    return ({usb: "USB", bluetooth: "Bluetooth", internal: "Built-in", dongle: "Wireless receiver"})[value] ?? "";
}
