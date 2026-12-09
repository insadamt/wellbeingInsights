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
        const search = find(root, page, "digitalActivityDeviceSearch");
        const toolbar = find(root, page, "digitalActivityDeviceToolbar");
        const title = find(root, page, "digitalActivityDeviceLibraryTitle");
        if (!search || !search.showClearButton || !search.outlined || search.width !== toolbar.width
                || title.font.pixelSize !== Theme.fontSizeXLarge || page.savedSections.length !== 3)
            throw new Error("Manage devices is missing grouped sections or compact search");
        search.forceActiveFocus();
        root.typeSearch(search, "U");
        if (!search.getActiveFocus()) throw new Error("Device search lost focus after one character");
        root.typeSearch(search, "SB MOUSE");
        if (page.visibleDevices.length !== 1 || page.savedSections[0]?.kind !== "mouse")
            throw new Error("Device search does not combine name and connection terms");
        search.text = "no-such-device";
        if (page.visibleDevices.length || !find(root, page, "digitalActivityNoDevices")?.visible)
            throw new Error("Empty device search did not show feedback");
        search.text = "";
        const mouse = savedRow(root, page, "Fixture USB mouse");
        if (!fits(mouse, page) || !mouse.libraryCard || mouse.height < 64 || mouse.transports.join() !== "usb" || !mouse.activeFocusOnTab)
            throw new Error("Saved device row lacks compact connection indicators or keyboard access");
        const touchpad = savedRow(root, page, "Fixture touchpad");
        if (!fits(find(root, mouse, "digitalActivityDevicePresence"), mouse) || mouse.presenceLabel !== "Connected"
                || touchpad?.presenceLabel !== "Disconnected")
            throw new Error("Device cards must show live connection separately from transport");
        mouse.clicked();
        root.stage = 143;
    } else if (root.stage === 143) {
        const activity = find(root, page, "digitalActivityDeviceDetailsActivity");
        if (!activity) return;
        const hero = find(root, page, "digitalActivityDeviceHero");
        const stats = find(root, hero, "digitalActivityDeviceSummaryStats");
        const count = find(root, hero, "digitalActivityDeviceIdentityCount");
        if (!fits(hero, page) || !stats || count?.text !== "1" || !fits(activity, hero))
            throw new Error("Device summary lost its activity action or linked count");
        if (!navigationVisible(root) || !fits(find(root, page, "digitalActivityLinkedIdentity"), page))
            throw new Error("Device details overflow or obscure navigation");
        activity.clicked();
        root.stage = 144;
    } else if (root.stage === 144) {
        const pointing = find(root, root.view, "digitalActivityPointing");
        if (!pointing?.visibleDevices.length) return;
        if (pointing.deviceKind === "touchpad") {
            if (pointing.report?.metrics?.clicks !== 15) return;
            const trackpad = find(root, pointing, "digitalActivityTrackpadIllustration");
            if (!fits(trackpad, pointing) || trackpad.clickCount !== "15"
                    || find(root, pointing, "digitalActivityMouseIllustration"))
                throw new Error("Touchpad filter did not show only the correctly scoped trackpad illustration");
            const padSummary = find(root, pointing, "digitalActivityPeripheralSummary");
            const baselineBadge = find(root, padSummary, "digitalActivityDeltaBadge");
            const padTotal = find(root, pointing, "digitalActivityTrackpadTotalComparison");
            if (baselineBadge?.labelText !== "No baseline" || padTotal?.labelText !== "No baseline")
                throw new Error("A measured touchpad needs a gray No baseline badge without old data");
            if (trackpad.leftCount !== "12" || trackpad.rightCount !== "3")
                throw new Error("Trackpad regions must show the real button totals");
            trackpad.buttonSelected("273");
            if (trackpad.selected !== "273" || trackpad.shareText !== "20.0%")
                throw new Error("Trackpad region selection did not update the click share");
            titleBack(root).clicked();
            root.stage = 145;
            return;
        }
        if (pointing.visibleDevices.length !== 1 || pointing.visibleDevices[0].name !== "Fixture USB mouse"
                || find(root, pointing, "digitalActivityAddDevice"))
            throw new Error("Pointing activity did not stay separate and scoped");
        if (pointing.report?.metrics?.clicks !== 108) return;
        if (pointing.report.button_delta["272"]?.percent !== 25
                || pointing.report.delta.down?.value !== 11)
            throw new Error("Pointing comparisons do not come from the previous period");
        const chart = find(root, pointing, "pointing_queryTrend");
        const selector = find(root, chart, "pointing_queryMetric");
        const more = find(root, pointing, "digitalActivitySupportingPointingStats");
        const breakdown = find(root, pointing, "digitalActivityPointingBreakdown");
        const mouse = find(root, breakdown, "digitalActivityMouseIllustration");
        const wheel = find(root, breakdown, "digitalActivityPointingScroll");
        if (!fits(chart, pointing) || !fits(selector, chart) || !fits(mouse, pointing) || !fits(wheel, pointing))
            throw new Error("Pointing bounds " + JSON.stringify([pointing.width, chart?.width, selector?.width,
                mouse?.width, wheel?.width, breakdown?.width, fits(chart, pointing), fits(selector, chart),
                fits(mouse, pointing), fits(wheel, pointing), chart?.height, selector?.visible,
                root.locate(chart, item => item.objectName === "pointing_queryMetric")?.visible,
                mouse?.mapToItem(pointing,0,0).x, wheel?.mapToItem(pointing,0,0).x]));
        const scrollBadge = find(root, wheel, "digitalActivityDeltaBadge");
        const buttonBadge = root.locate(breakdown, item => item.objectName === "digitalActivityDeltaBadge" && item.visible && item.delta?.percent === 25);
        const scrollArt = find(root, wheel, "digitalActivityScrollIllustration");
        const scrollTotal = find(root, wheel, "digitalActivityScrollTotal");
        const scrollTotalBadge = find(root, wheel, "digitalActivityScrollTotalComparison");
        if (scrollTotalBadge?.delta?.seconds !== -3)
            throw new Error("Scroll total badge must compare against the previous period");
        if (!selector.showLabel || !scrollBadge || !buttonBadge || !fits(scrollArt, wheel)
                || Number(scrollTotal?.text) !== 184)
            throw new Error("Pointing labels or directional scroll total and illustration are missing");
        if (breakdown.mapToItem(pointing, 0, 0).y < chart.mapToItem(pointing, 0, chart.height).y)
            throw new Error("Pointing breakdown overlaps the chart");
        if (!more) throw new Error("Supporting stats cannot be opened");
        if (root.view.width > 450) {
            if (breakdown.width >= 630 && breakdown.columns !== 2)
                throw new Error("Wide pointing cards did not sit side-by-side");
            if (!pointing.supportingStatsOpen) more.clicked();
            if (!pointing.supportingStatsOpen) throw new Error("Supporting stats did not expand");
            mouse.buttonSelected("273");
            if (mouse.selected !== "273" || mouse.leftCount !== "100" || mouse.rightCount !== "8"
                    || mouse.shareText !== "7.4%")
                throw new Error("Mouse illustration did not update the selected share and counts");
            root.resizeDeviceFixture();
            return;
        }
        if (breakdown.columns !== 1) throw new Error("Narrow pointing cards did not stack");
        const right = root.locate(breakdown, item => item.objectName === "digitalActivityPointingButtonPick" && item.text === "Right");
        if (!right || mouse.selected !== "273") throw new Error("Pointing selection did not survive resize");
        right.clicked();
        pointing.deviceId = "";
        find(root, pointing, "digitalActivityPointingType").valueChanged("touchpad");
    } else if (root.stage === 145) {
        if (!page?.detailDevice) return;
        titleBack(root).clicked();
        savedRow(root, page, page.catalog.devices.find(device => device.kind === "keyboard").name).clicked();
        root.stage = 146;
    } else if (root.stage === 146) {
        const activity = find(root, page, "digitalActivityDeviceDetailsActivity");
        if (!activity) return;
        activity.clicked();
        root.stage = 147;
    } else if (root.stage === 147) {
        const keyboard = find(root, root.view, "digitalActivityKeyboard");
        if (!keyboard?.deviceId.startsWith("device:")) return;
        const selector = find(root, keyboard, "digitalActivityKeyboardDeviceSelector");
        if (!selector?.text.startsWith("Fixture keyboard with a very long name")) return;
        const label = root.locate(selector, item => item !== selector && item.text === selector.text && item.visible && item.elide === 1);
        if (!fits(selector, keyboard) || !selector.tooltipText || !fits(label, selector))
            throw new Error("Long selected keyboard name must ellipsize inside the control with full text available");
        if (root.view.width > 450) {
            root.resizeDeviceFixture();
            return;
        }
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
        if (!fits(edit, page) || !fits(find(root, page, "digitalActivityDeviceDetailsActivity"), page)
            || !fits(find(root, page, "digitalActivityDeviceDetailsDelete"), page))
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
        let match = find(root, page, "digitalActivityMergeCandidate");
        if (!match || page.compatible.length !== 1 || match.device.name !== "Fixture USB mouse" || !fits(match, page))
            throw new Error("Merge shows incompatible devices or exceeds the narrow viewport");
        const search = find(root, page, "digitalActivityMergeSearch");
        if (!fits(search, page)) throw new Error("Merge search is missing or clips");
        search.forceActiveFocus();
        root.typeSearch(search, "z");
        if (!search.getActiveFocus() || page.visibleMergeCandidates.length)
            throw new Error("Merge search lost focus or kept nonmatching candidates");
        root.typeSearch(search, "yx");
        if (!search.getActiveFocus() || search.text !== "zyx")
            throw new Error("Merge search did not retain typing focus");
        search.clear();
        match = find(root, page, "digitalActivityMergeCandidate");
        const primary = find(root, page, "digitalActivityMergePrimary");
        const all = find(root, page, "digitalActivityMergeSelectAll");
        const action = find(root, page, "digitalActivityMergeConfirm");
        if (!primary?.mergePrimary || primary.enabled || action.enabled || !navigationVisible(root)
                || find(root, page, "digitalActivityDeviceName") || !fits(action, page))
            throw new Error("Merge must keep the primary locked, omit renaming, and start disabled");
        all.clicked();
        if (!page.mergeMembers.some(member => member.id === match.device.id) || !action.enabled || page.mergeSelectionCount !== 1)
            throw new Error("Select all did not select compatible devices");
        search.text = "nomatch";
        if (!action.enabled || page.mergeSelectionCount !== 1)
            throw new Error("Filtering dropped a selected device");
        search.clear();
        all.clicked();
        if (action.enabled || page.mergeSelectionCount) throw new Error("Clear selection left devices checked");
        find(root, page, "digitalActivityMergeCancel").clicked();
        if (page.page !== "detail") throw new Error("Cancel did not return to the primary device");
        find(root, page, "digitalActivityDeviceDetailsMerge").clicked();
        find(root, page, "digitalActivityMergeCandidate").clicked();
        find(root, page, "digitalActivityMergeConfirm").clicked();
        root.stage = 153;
    } else if (root.stage === 153) {
        if (page?.detailDevice?.identities.length !== 2 || page.pending) return;
        if (page.detailDevice.name !== "Portable mouse" || !navigationVisible(root)) throw new Error("Merge lost its name or navigation");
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
        titleBack(root).clicked();
        savedRow(root, page, "Separated mouse").clicked();
        find(root, page, "digitalActivityDeviceDetailsDelete").clicked();
        if (!navigationVisible(root) || !fits(find(root, page, "digitalActivityDeviceDeleteConfirm"), page))
            throw new Error("Delete confirmation overflows at narrow width or hides navigation");
        find(root, page, "digitalActivityDeviceDeleteCancel").clicked();
        if (page.page !== "detail" || page.detailDevice?.name !== "Separated mouse")
            throw new Error("Canceling delete changed the saved device");
        find(root, page, "digitalActivityDeviceDetailsDelete").clicked();
        find(root, page, "digitalActivityDeviceDeleteConfirm").clicked();
        root.stage = 155;
    } else if (root.stage === 155) {
        if (page?.pending || page?.page !== "list" || page.catalog.devices.some(device => device.name === "Separated mouse")) return;
        const search = find(root, page, "digitalActivityDeviceSearch");
        if (!fits(search, page) || !fits(find(root, page, "digitalActivityAddDevice"), page))
            throw new Error("Narrow Manage devices toolbar overflows");
        if (savedRow(root, page, "Separated mouse") || !savedRow(root, page, "Portable mouse") || page.catalog.detections.length !== 2)
            throw new Error("Delete did not return only the removed hardware to Add device");
        root.view.navigate("screens");
        root.stage = 156;
    } else if (root.stage === 156 || root.stage === 157) {
        const screen = find(root, root.view, "digitalActivityScreens");
        if (screen?.report?.metrics?.clicks !== 2) return;
        const summary = find(root, screen, "digitalActivityPeripheralSummary");
        const trend = find(root, screen, "screen_queryTrend");
        const metric = find(root, trend, "screen_queryMetric");
        const distribution = find(root, screen, "digitalActivityScreenDistribution");
        const heatmap = find(root, screen, "digitalActivityScreenHeatmap");
        const monitor = find(root, heatmap, "digitalActivityScreenMonitor");
        const specs = find(root, heatmap, "digitalActivityScreenHeatmapSpecifications");
        if (!fits(summary, screen) || !fits(metric, trend) || !fits(distribution, screen) ||
                !fits(monitor, heatmap) || !fits(specs, heatmap))
            throw new Error("Screen activity cards, selectors or monitor overflow");
        if (screen.report.screens.length !== 2 || !trend.showMetricSubtitle || screen.report.delta.clicks?.percent !== 100 ||
                !find(root, summary, "digitalActivityDeltaBadge") || specs.screens.length !== 1)
            throw new Error("Screens report lost a real baseline, physical display, or embedded specifications");
        const selector = find(root, heatmap, "digitalActivityHeatmapMetric");
        if (root.stage === 156) {
            selector.valueChanged("movement");
            if (heatmap.metric !== "movement") throw new Error("Heatmap metric selector stopped changing datasets");
            root.resizeDeviceFixture(1140);
            root.stage = 157;
            return;
        }
        if (root.view.width < 900) return;
        const screenTile = root.locate(summary, item => item.objectName === "digitalActivitySummaryValue" && item.visible);
        if (!screenTile || monitor.width > 500 || heatmap.metric !== "movement")
            throw new Error("Wide Screens layout did not preserve the selected metric and the summary band");
        console.warn("STARTUP_UI_PASS", "wide and narrow device management and Screens redesign");
        Qt.quit();
    }
}
