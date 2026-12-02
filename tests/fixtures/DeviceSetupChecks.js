// Exercises saved devices, responsive native rows, Back, and real archive operations in the isolated DMS fixture.

function find(root, parent, name) {
    return root.locate(parent, item => item.objectName === name && item.visible);
}

function navigationVisible(root) {
    const tabs = find(root, root.view, "digitalActivityPrimaryNavigation");
    return tabs && Math.abs(tabs.mapToItem(root.view, tabs.width / 2, 0).x - root.view.width / 2) <= 1
        && find(root, root.view, "digitalActivitySectionNavigation");
}

function titleBack(root) {
    const back = find(root, root.view.parent, "digitalActivityBack");
    if (!back || back.mapToItem(root.view, 0, 0).y >= 0)
        throw new Error("Device Back must be in the window header");
    return back;
}

function fits(element, viewport) {
    const start = element?.mapToItem(viewport, 0, 0).x;
    return element && start >= -1 && start + element.width <= viewport.width + 1;
}

function savedRow(root, page, label) {
    return root.locate(page, item => item.visible && item.objectName === "digitalActivitySavedDevice" && item.device.name === label);
}

function confirm(root, page, name) {
    const text = find(root, page, "digitalActivityDeviceName");
    const action = find(root, page, "digitalActivityDeviceConfirm");
    if (!text || !action) throw new Error("Missing editable native confirmation");
    text.text = name;
    if (!action.enabled) throw new Error("Confirmation is disabled");
    action.clicked();
}

function step(root) {
    const page = find(root, root.view, "digitalActivityManageDevices");
    if (root.stage === 142) {
        if (!page?.loaded) return;
        if (page.catalog.devices.length !== 3 || page.catalog.detections.length !== 2 || !navigationVisible(root))
            throw new Error("Saved devices and detections are mixed or navigation moved");
        const mouse = savedRow(root, page, "Fixture USB mouse");
        if (!fits(mouse, page) || mouse.transports.join() !== "usb" || !mouse.activeFocusOnTab)
            throw new Error("Saved device row lacks compact connection indicators or keyboard access");
        mouse.clicked();
        root.stage = 143;
    } else if (root.stage === 143) {
        const activity = find(root, page, "digitalActivityDeviceDetailsActivity");
        if (!activity) return;
        if (!navigationVisible(root) || !fits(find(root, page, "digitalActivityLinkedIdentity"), page))
            throw new Error("Device details overflow or obscure navigation");
        activity.clicked();
        root.stage = 144;
    } else if (root.stage === 144) {
        const pointing = find(root, root.view, "digitalActivityPointing");
        if (!pointing?.visibleDevices.length) return;
        if (pointing.visibleDevices.length !== 1 || pointing.visibleDevices[0].name !== "Fixture USB mouse"
                || find(root, pointing, "digitalActivityAddDevice"))
            throw new Error("Pointing activity did not stay separate and scoped");
        titleBack(root).clicked();
        if (page) throw new Error("The manager remained visible over the pointing report");
        root.stage = 145;
    } else if (root.stage === 145) {
        if (!page?.detailDevice) return;
        titleBack(root).clicked();
        savedRow(root, page, "Fixture keyboard").clicked();
        root.stage = 146;
    } else if (root.stage === 146) {
        const activity = find(root, page, "digitalActivityDeviceDetailsActivity");
        if (!activity) return;
        activity.clicked();
        root.stage = 147;
    } else if (root.stage === 147) {
        const keyboard = find(root, root.view, "digitalActivityKeyboard");
        if (!keyboard?.deviceId.startsWith("device:")) return;
        if (find(root, keyboard, "digitalActivityDeviceHub")) throw new Error("Keyboard stats contain management");
        titleBack(root).clicked();
        root.stage = 148;
    } else if (root.stage === 148) {
        if (page?.page !== "detail") return;
        titleBack(root).clicked();
        find(root, page, "digitalActivityAddDevice").clicked();
        root.resizeDeviceFixture();
        root.stage = 149;
    } else if (root.stage === 149) {
        if (root.view.width > 450 || page?.page !== "detect") return;
        const detected = root.locate(page, item => item.visible && item.detection?.name === "Pending Bluetooth mouse");
        const add = find(root, detected, "digitalActivityAddDetection");
        if (!navigationVisible(root) || !fits(detected, page) || !fits(add, page) || page.contentWidth !== page.width)
            throw new Error("Narrow detection rows clip or navigation moved");
        if (savedRow(root, page, "Fixture keyboard")) throw new Error("Add device shows saved rows");
        add.clicked();
        titleBack(root).clicked();
        if (page.page !== "detect") throw new Error("Cancel Add did not return to detections");
        find(root, root.locate(page, item => item.visible && item.detection?.name === "Pending Bluetooth mouse"),
            "digitalActivityAddDetection").clicked();
        if (!fits(find(root, page, "digitalActivityDeviceName"), page)) throw new Error("Narrow name field overflows");
        const type = find(root, page, "digitalActivityDeviceType");
        if (!fits(type, page) || type.currentValue !== "mouse")
            throw new Error("Add must show the suggested device type in the narrow form");
        type.valueChanged("touchpad");
        confirm(root, page, "Travel mouse");
        root.stage = 150;
    } else if (root.stage === 150) {
        const saved = savedRow(root, page, "Travel mouse");
        if (!saved) return;
        if (saved.device.kind !== "touchpad") throw new Error("Add ignored the selected device type");
        saved.clicked();
        root.stage = 151;
    } else if (root.stage === 151) {
        const edit = find(root, page, "digitalActivityDeviceDetailsEdit");
        if (!edit) return;
        if (!fits(edit, page) || !fits(find(root, page, "digitalActivityDeviceDetailsActivity"), page))
            throw new Error("Narrow details actions overflow");
        edit.clicked();
        const type = find(root, page, "digitalActivityDeviceType");
        if (type?.currentValue !== "touchpad") throw new Error("Edit did not load the saved type");
        type.valueChanged("mouse");
        confirm(root, page, "Portable mouse");
        root.stage = 152;
    } else if (root.stage === 152) {
        if (page?.detailDevice?.name !== "Portable mouse") return;
        const merge = find(root, page, "digitalActivityDeviceDetailsMerge");
        if (!merge) return;
        merge.clicked();
        const match = find(root, page, "digitalActivityMergeCandidate");
        if (!match || page.compatible.length !== 1 || match.device.name !== "Fixture USB mouse" || !fits(match, page))
            throw new Error("Merge shows incompatible devices or exceeds the narrow viewport");
        match.clicked();
        confirm(root, page, "Merged mouse");
        root.stage = 153;
    } else if (root.stage === 153) {
        if (page?.detailDevice?.identities.length !== 2 || page.pending) return;
        if (page.detailDevice.name !== "Merged mouse" || !navigationVisible(root)) throw new Error("Merge lost its name or navigation");
        const separate = find(root, page, "digitalActivitySeparateIdentity");
        if (!separate) return;
        separate.clicked();
        confirm(root, page, "Separated mouse");
        root.stage = 154;
    } else if (root.stage === 154) {
        if (!page?.catalog.devices.some(device => device.name === "Separated mouse") || page.pending) return;
        if (page.detailDevice?.identities.length !== 1) throw new Error("Separate did not detach one identity");
        titleBack(root).clicked();
        find(root, page, "digitalActivityAddDevice").clicked();
        if (page.catalog.detections.length !== 1 || page.catalog.detections[0].name !== "Spare receiver")
            throw new Error("An already saved device returned to Add device");
        console.warn("STARTUP_UI_PASS", "wide and narrow device management, shared Back, scoped activity, add, edit, merge and separate");
        Qt.quit();
    }
}
