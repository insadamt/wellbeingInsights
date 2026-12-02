// Exercises native device setup, independent adds, merging, type correction, and separation through the real daemon.

function navigationVisible(root) {
    return !!root.locate(root.view, item => item.objectName === "digitalActivityPrimaryNavigation")?.visible
        && !!root.locate(root.view, item => item.objectName === "digitalActivitySectionNavigation")?.visible;
}

function titleBack(root) {
    const back = root.locate(root.view.parent, item => item.objectName === "digitalActivityBack" && item.visible);
    if (!back || back.parent === root.view || back.mapToItem(root.view, 0, 0).y >= 0)
        throw new Error("Device Back must be in the window header");
    return back;
}

function fitsHorizontally(element, viewport) {
    const start = element?.mapToItem(viewport, 0, 0).x;
    return element && start >= -1 && start + element.width <= viewport.width + 1;
}

function step(root) {
    if (root.stage === 142) {
        const keyboard = root.locate(root.view, item => item.objectName === "digitalActivityKeyboard");
        const hub = root.locate(keyboard, item => item.objectName === "digitalActivityDeviceHub");
        if (hub?.catalog.devices.length !== 3) return;
        root.view.navigate("manageDevices");
        root.stage = 144;
    } else if (root.stage === 144) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        if (page?.catalog.devices.length !== 3 || !page.catalog.connections.some(connection => connection.status === "connected")) return;
        if (!root.locate(page, item => item.text === "Add device"))
            throw new Error("Manage devices lacks the native add action");
        const search = root.locate(page, item => item.objectName === "digitalActivityDeviceSearch");
        const filter = root.locate(page, item => item.objectName === "digitalActivityDeviceTypeFilter");
        if (!search || !filter || search.height !== filter.height || search.labelText !== "" || !search.showClearButton || search.y !== filter.y)
            throw new Error("Device search is not a compact inline field");
        search.text = "TOUCHPAD";
        if (page.visibleDevices.length !== 1 || page.visibleDevices[0].kind !== "touchpad")
            throw new Error("Device search did not filter the saved list");
        const clear = root.locate(search, item => item.objectName === "clearButton" && item.visible);
        if (!clear) throw new Error("Device search has no clear affordance");
        clear.clicked();
        if (page.visibleDevices.length !== 3)
            throw new Error("Clearing device search did not restore results");
        const row = root.locate(page, item => item.label === "Fixture USB mouse" && item.trailingIcon === "chevron_right");
        if (!row) throw new Error("Device library lacks compact saved row");
        row.clicked();
        if (!page.detailDevice || !page.backDestination) throw new Error("Device row did not open details");
        titleBack(root).clicked();
        if (page.detailDevice) throw new Error("Title-bar Back did not return to the device library");
        if (root.locate(page, item => item.label === "Pending Bluetooth mouse" && item.visible))
            throw new Error("A detected connection appeared in the saved list");
        root.locate(page, item => item.text === "Add device" && item.visible).clicked();
        root.stage = 145;
    } else if (root.stage === 145) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
        if (!editor) return;
        if (!navigationVisible(root))
            throw new Error("Add device hid the main or contextual navigation");
        const pending = root.locate(editor, item => item.label === "Pending Bluetooth mouse" && item.visible);
        if (!pending?.activeFocusOnTab || editor.candidates.some(connection => connection.id === "d".repeat(64)))
            throw new Error("Available device picker mixed saved and new sources");
        pending.clicked();
        if (editor.step !== 1 || editor.selected.length !== 2 || editor.deviceKind !== "mouse")
            throw new Error("One device row did not open confirmation with all its available sources");
        editor.deviceName = "Travel mouse";
        titleBack(root).clicked();
        if (editor.step !== 0 || !pending.highlighted)
            throw new Error("Add device did not preserve selection through Back");
        pending.clicked();
        const title = root.locate(editor, item => item.objectName === "digitalActivityDeviceSetupTitle");
        if (title?.text !== "Confirm device" || !navigationVisible(root) || editor.deviceName !== "Travel mouse")
            throw new Error("Confirm device lost its heading, draft, or navigation");
        root.locate(editor, item => item.text === "Add device" && item.visible).clicked();
        root.stage = 146;
    } else if (root.stage === 146) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const device = page.catalog.devices.find(device => device.name === "Travel mouse");
        if (!device || page.pending) return;
        if (!navigationVisible(root)) throw new Error("Navigation is missing after Add device");
        page.begin("edit", device);
        root.stage = 147;
    } else if (root.stage === 147) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
        if (!editor) return;
        editor.deviceName = "Portable mouse";
        editor.deviceKind = "touchpad";
        editor.save();
        root.stage = 148;
    } else if (root.stage === 148) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const device = page.catalog.devices.find(device => device.name === "Portable mouse");
        if (!device || page.pending) return;
        page.begin("add", null);
        root.stage = 149;
    } else if (root.stage === 149) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
        if (!editor) return;
        const hardware = root.locate(editor, item => item.label === "Spare receiver");
        if (!hardware?.visible) throw new Error("Missing available receiver");
        hardware.clicked();
        const add = root.locate(editor, item => item.text === "Add device" && item.visible);
        if (!add?.enabled || root.locate(editor, item => item.text === "Link to an existing device"))
            throw new Error("A detected connection could not be added independently");
        add.clicked();
        root.stage = 154;
    } else if (root.stage === 154) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const saved = page.catalog.devices.find(device => device.name === "Spare receiver");
        if (page.pending || !saved) return;
        if (saved.connections.length !== 1 || page.catalog.devices.find(device => device.name === "Portable mouse")?.connections.length !== 1)
            throw new Error("Adding the receiver changed the existing device");
        root.locate(page, item => item.text === "Merge devices" && item.visible).clicked();
        root.locate(page, item => item.label === "Spare receiver" && item.visible).clicked();
        root.locate(page, item => item.label === "Portable mouse" && item.visible).clicked();
        const type = root.locate(page, item => item.visible && item.optionValues?.includes("touchpad")
            && item.optionValues?.includes("mouse") && item.optionValues.length === 2);
        if (!type) throw new Error("Merge did not offer the selected device types");
        type.valueChanged("touchpad");
        page.mergeName = "Portable mouse";
        const merge = root.locate(page, item => item.visible && item.text === "Merge" && item.variant === "filled");
        if (!merge?.enabled) throw new Error("Selecting two saved devices did not enable Merge");
        merge.clicked();
        root.stage = 150;
    } else if (root.stage === 150) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const device = page.catalog.devices.find(device => device.name === "Portable mouse");
        if (page.pending || device?.connections.length !== 2) return;
        if (device.kind !== "touchpad" || !device.connections.some(connection => connection.transport === "usb"))
            throw new Error("The selected type or USB connection was lost");
        if (!device.connections.every(connection => connection.detected_since))
            throw new Error("Observed connection timing was lost");
        page.begin("separate", device);
        root.stage = 151;
    } else if (root.stage === 151) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
        if (!editor) return;
        editor.choose(page.catalog.connections.find(connection => connection.id === "9".repeat(64)));
        editor.deviceName = "Desk mouse";
        editor.save();
        root.stage = 152;
    } else if (root.stage === 152) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        if (page.pending || !page.catalog.devices.some(device => device.name === "Desk mouse")) return;
        root.view.switchArea("wellbeing");
        root.view.switchArea("devices");
        if (root.view.currentSection !== "manageDevices")
            throw new Error("Devices lost the Manage devices destination");
        root.resizeDeviceFixture();
        root.stage = 155;
    } else if (root.stage === 155) {
        if (root.view.width > 450) return;
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const search = root.locate(page, item => item.objectName === "digitalActivityDeviceSearch");
        const filter = root.locate(page, item => item.objectName === "digitalActivityDeviceTypeFilter");
        if (page.contentWidth !== page.width || filter.y <= search.y || !fitsHorizontally(filter, page))
            throw new Error("Device filters did not stack within the narrow layout");
        root.locate(page, item => item.text === "Add device" && item.visible).clicked();
        root.stage = 156;
    } else if (root.stage === 156) {
        const page = root.locate(root.view, item => item.objectName === "digitalActivityManageDevices");
        const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
        if (!editor) return;
        if (editor.candidates.length || !root.locate(editor, item => item.visible && item.text === "No devices available to add."))
            throw new Error("The picker did not distinguish an empty inventory from the saved list");
        if (!navigationVisible(root) || !fitsHorizontally(editor, page))
            throw new Error("Narrow Add device lost navigation or overflows");
        titleBack(root).clicked();
        if (!page.browsing) throw new Error("Back did not return to the saved list");
        console.warn("STARTUP_UI_PASS", "wide and narrow add, title Back, saved-device merge and separation");
        Qt.quit();
    }
}
