// Exercises native device setup, assignment, type correction, and separation through the real daemon.

function step(root) {
if (root.stage === 142) {
                    const keyboard = root.locate(root.view, item => item.objectName === "digitalActivityKeyboard");
                    const hub = root.locate(keyboard, item => item.objectName === "digitalActivityDeviceHub");
                    if (hub?.catalog.devices.length !== 3) return;
                    root.view.navigate("pointing");
                    root.stage = 144;
                } else if (root.stage === 144) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    if (page?.catalog.devices.length !== 3) return;
                    if (!root.locate(page, item => item.text === "Add device"))
                        throw new Error("Pointing Devices lacks the native add action");
                    page.begin("add", null);
                    root.stage = 145;
                } else if (root.stage === 145) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
                    if (!editor) return;
                    const pending = page.catalog.connections.find(connection => connection.id === "f".repeat(64));
                    editor.choose(pending);
                    editor.deviceName = "Travel mouse";
                    editor.save();
                    root.stage = 146;
                } else if (root.stage === 146) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    const device = page.catalog.devices.find(device => device.name === "Travel mouse");
                    if (!device || page.pending) return;
                    page.begin("edit", device);
                    root.stage = 147;
                } else if (root.stage === 147) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
                    if (!editor) return;
                    editor.deviceName = "Portable mouse";
                    editor.deviceKind = "touchpad";
                    editor.save();
                    root.stage = 148;
                } else if (root.stage === 148) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    const device = page.catalog.devices.find(device => device.name === "Portable mouse");
                    if (!device || page.pending) return;
                    page.begin("add", null);
                    root.stage = 149;
                } else if (root.stage === 149) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
                    if (!editor) return;
                    editor.choose(page.catalog.connections.find(connection => connection.id === "d".repeat(64)));
                    editor.target = page.catalog.devices.find(device => device.name === "Portable mouse").id;
                    editor.connectionMode = "dongle";
                    editor.save();
                    root.stage = 150;
                } else if (root.stage === 150) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    const device = page.catalog.devices.find(device => device.name === "Portable mouse");
                    if (page.pending || device?.connections.length !== 2) return;
                    if (device.kind !== "touchpad" || !device.connections.some(connection => connection.transport === "dongle"))
                        throw new Error("Type correction or dongle mode was lost");
                    if (!device.connections.every(connection => connection.last_connected))
                        throw new Error("Observed connection timing was lost");
                    page.begin("separate", device);
                    root.stage = 151;
                } else if (root.stage === 151) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    const editor = root.locate(page, item => item.objectName === "digitalActivityDeviceEditor");
                    if (!editor) return;
                    editor.choose(page.catalog.connections.find(connection => connection.id === "d".repeat(64)));
                    editor.deviceName = "Desk mouse";
                    editor.save();
                    root.stage = 152;
                } else if (root.stage === 152) {
                    const page = root.locate(root.view, item => item.objectName === "digitalActivityPointing");
                    if (page.pending || !page.catalog.devices.some(device => device.name === "Desk mouse")) return;
                    root.view.switchArea("wellbeing");
                    root.view.switchArea("devices");
                    if (root.view.currentSection !== "pointing")
                        throw new Error("Devices lost the Pointing Devices destination");
                    console.warn("STARTUP_UI_PASS", "compact dashboard; Today/app routing; calendar; minimize/restore; 150-row cache; merge preview/confirm/individual separation; bounded long chart; narrow/reduced motion; data controls; window release");
                    Qt.quit();
                }
}
