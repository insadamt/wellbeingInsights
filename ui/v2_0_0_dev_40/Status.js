// What each collector state means to the user, in one place for page notices and sidebar marks.
.pragma library

const KEYBOARD = {
    connecting: "Connecting to the device collector…", setup_required: "The device collector is not set up",
    permission_denied: "The device collector was denied access", incompatible: "The device collector needs an update",
    no_keyboard: "No saved keyboard is connected", disabled: "Device tracking is paused", suspended: "Tracking is suspended",
    session_unavailable: "Tracking needs a local graphical session", archive_error: "Key counts could not be saved",
    unavailable: "The device collector is not running"
};
const POINTING = {
    connecting: "Connecting to the device collector…", update_required: "Update the device collector to record pointing",
    setup_required: "The device collector is not set up", no_reader: "No saved pointing device is recording",
    archive_error: "Pointing activity could not be saved", suspended: "Tracking is suspended", disabled: "Device tracking is paused",
    permission_denied: "The device collector was denied access", unavailable: "The device collector is not running",
    incompatible: "The device collector needs an update"
};
const SCREENS = {
    disabled: "Device tracking is paused", unavailable: "The screen provider is not running", unsupported: "Screen tracking needs Hyprland",
    awaiting_provider: "The screen provider is not enabled", archive_error: "Screen activity could not be saved"
};
const FAULTS = ["setup_required", "permission_denied", "incompatible", "archive_error", "unavailable", "update_required", "session_unavailable", "awaiting_provider"];

function message(source, state) {
    return ({keyboard: KEYBOARD, pointing: POINTING, screens: SCREENS})[source]?.[state] ?? "";
}
// A pause the user chose, or a moment of connecting, is not a fault.
function isFault(state) { return FAULTS.includes(state); }

// {page: message} for every source that should be recording and is not.
function alerts(controller, tr) {
    const result = {};
    if (!controller) return result;
    const states = {keyboard: controller.keyboardState, pointing: controller.pointingState, screens: controller.screenState};
    for (const source of Object.keys(states))
        if (isFault(states[source])) result[source] = tr(message(source, states[source]));
    return result;
}
