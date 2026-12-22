// Shares device and connection labels and Material icons across Digital Activity destinations.
.pragma library

function kind(value) { return ({keyboard: "Keyboard", mouse: "Mouse", touchpad: "Touchpad", screen: "Screen"})[value] ?? "Device"; }
function icon(value) { return ({keyboard: "keyboard", mouse: "mouse", touchpad: "touchpad_mouse", screen: "monitor"})[value] ?? "devices_other"; }
function transport(value) { return ({usb: "USB", bluetooth: "Bluetooth"})[value] ?? "Unknown"; }
function transportIcon(value) { return ({usb: "usb", bluetooth: "bluetooth"})[value] ?? "help_outline"; }
function transports(device) {
    return [...new Set((device?.identities ?? []).map(identity => identity.transport))];
}
// Whether new hardware is probably this saved device: the same kind under the same printed name, and not here otherwise.
function continues(device, hardware) {
    const linked = device.identities ?? [];
    return device.kind === hardware.kind && linked.some(identity => identity.name === hardware.name) && !linked.some(identity => identity.status === "connected");
}

function matches(device, query, translate) {
    const terms = query.toLowerCase().trim().split(/\s+/).filter(Boolean);
    const linked = (device.identities ?? []).map(identity => identity.name + " " + (identity.connector ?? ""));
    const labels = [device.name, device.connector ?? "", translate(kind(device.kind))];
    const haystack = labels.concat(linked, transports(device).map(value => translate(transport(value)))).join(" ").toLowerCase();
    return terms.every(term => haystack.includes(term));
}
