// Shares device and connection labels and Material icons across Digital Activity destinations.
.pragma library

function kind(value) { return ({keyboard: "Keyboard", mouse: "Mouse", touchpad: "Touchpad"})[value] ?? "Device"; }
function icon(value) { return ({keyboard: "keyboard", mouse: "mouse", touchpad: "touchpad_mouse"})[value] ?? "devices_other"; }
function transport(value) { return ({usb: "USB", bluetooth: "Bluetooth"})[value] ?? "Unknown"; }
function transportIcon(value) { return ({usb: "usb", bluetooth: "bluetooth"})[value] ?? "help_outline"; }
function transports(device) {
    return [...new Set((device?.identities ?? []).map(identity => identity.transport))];
}
