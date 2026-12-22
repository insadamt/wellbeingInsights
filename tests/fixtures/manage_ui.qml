// Everything that changes saved data, through its sheets: combining and separating apps, adding, renaming, combining
// and deleting devices, tracking settings, export, backup, restore and deletion. Works on the throwaway archive that
// check_startup_ui.py seeds. Depends on UiSteps.qml.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import "Plugin" as Plugin

ShellRoot {
    id: root
    readonly property var view: ui.matching(daemon.independentWindow?.contentItem ?? null, item => typeof item.queryKey === "string")[0] ?? null
    readonly property var page: view?.page ?? null
    readonly property string folder: Quickshell.env("XDG_STATE_HOME")
    property string mouse: ""
    readonly property string tiles: "plugin_wellbeingInsights"
    function settled() { return !daemon.busy && daemon.pending.length === 0; }
    function devices(kind) { return root.page.catalog.devices.filter(device => device.kind === kind); }
    // While the list is rebuilt its old rows are still there for a moment, so a row counts once it is the only one.
    function row(name) {
        const rows = ui.all("digitalActivitySavedDevice");
        return settled() && rows.length === page.catalog.devices.length ? rows.find(item => item.device.name === name) ?? null : null;
    }
    // A sheet that is open, sliding in or out; steps act on it only once it is `opened`. Popups are not items, so it is
    // reached through its page.
    function open(name) {
        const sheet = ui.sheets(root.view).find(item => item.objectName === name && item.visible) ?? null;
        if (sheet?.opened) ui.equal(ui.cut(sheet.contentItem), [], "Cut text in " + name);
        return sheet;
    }
    function accept(path) {
        const dialog = ui.anywhere(root.view, item => item.browserType === "wellbeingArchive");
        if (!dialog?.opened) return false;
        dialog.accepted([path]);
        return true;
    }

    QtObject {
        id: service
        property var controller: null
        signal pluginDataChanged(string pluginId)
        function loadPluginData(id, key, fallback) { return fallback; }
        // The badges read their style from DMS's store, which is where the real service puts every setting.
        function savePluginData(id, key, value) { SettingsData.setPluginSetting(id, key, value); }
        function setGlobalVar(id, name, value) { controller = value; }
        function getGlobalVar(id, name, fallback) { return controller ?? fallback; }
    }
    Plugin.InsightsDaemon { id: daemon; pluginId: "wellbeingInsights"; pluginService: service }
    Component.onCompleted: { Style.theme = Theme; Style.settings = SettingsData; daemon.openWindow("", "apps"); }

    UiSteps {
        id: ui
        check: "MANAGE_UI"
        scope: root.view?.Window.window?.contentItem ?? null
        onFinished: passed => Qt.exit(passed ? 0 : 1)
        steps: [
            // ===== Apps =====
            ["the catalog lists every app with its use", () => {
                // The probable duplicate is announced on its own view.
                if (root.view?.currentSection !== "apps" || !ui.shows("160 apps") || !ui.shows("Duplicates 1")) return false;
                ui.expect(ui.shows("30s"), "Total time is missing");
            }],
            ["selecting apps needs two, and Escape leaves the selection", () => {
                if (!root.page.selecting) { ui.click("wellbeingStartSelection"); return false; }
                const rows = ui.matching(ui.named("wellbeingAppManager"), item => item.selecting === true && item.app !== undefined);
                // The bar with the actions slides in a moment after choosing begins.
                if (rows.length < 2 || !ui.named("wellbeingReviewSelection")) return false;
                if (root.page.chosen.length === 0) { ui.click(rows[0]); ui.expect(!ui.named("wellbeingReviewSelection").enabled, "One app can already be combined"); ui.click(rows[1]); }
                ui.expect(ui.named("wellbeingReviewSelection").enabled, "Two apps cannot be combined");
                ui.press(Qt.Key_Escape);
                ui.equal([root.page.selecting, root.page.chosen.length], [false, 0], "Selection after Escape");
            }],
            ["a suggested pair opens the combining sheet with its result", () => {
                if (root.page.view !== "duplicates") { root.page.view = "duplicates"; return false; }
                const button = ui.named("wellbeingReviewSuggestion"), form = root.open("wellbeingCombineSheet");
                if (!form) { if (button && root.settled()) ui.click(button); return false; }
                if (!form.opened) return false;
                if (form.apps.length !== 2) return false;
                ui.equal(ui.named("wellbeingMergeName").text, "Test Editor", "Suggested name");
                ui.equal(form.icons.length, 2, "Icons to choose from");
                ui.expect(ui.shows("1m"), "The combined total is missing: " + ui.texts(ui.named("wellbeingMergeName").parent));
                form.iconId = form.icons[1].canonical_id;
                ui.named("wellbeingMergeName").text = "My tools";
                ui.click("wellbeingConfirmMerge");
            }],
            ["the pair counts as one app afterwards", () => {
                if (root.page.groups.length !== 1 || !root.settled()) return false;
                ui.expect(!root.open("wellbeingCombineSheet"), "The sheet stayed open");
                ui.equal([root.page.groups[0].app.name, root.page.groups[0].members.length], ["My tools", 2], "Combined app");
                ui.equal(root.page.pairs.length, 0, "Suggestions left");
                root.page.view = "combined";
            }],
            ["a combined app is renamed in its sheet", () => {
                const form = root.open("wellbeingGroupEditor");
                if (root.page.groups[0]?.app.name === "Editors") return !form && root.settled();
                if (!form) { if (ui.named("wellbeingMergedGroup")) ui.once("open group", () => ui.click("wellbeingMergedGroup")); return false; }
                if (!form.opened) return false;
                ui.once("rename app", () => {
                    ui.expect(!ui.named("wellbeingSaveGroup").enabled, "Save is on although nothing changed");
                    ui.named("wellbeingGroupName").text = "Editors";
                    ui.click("wellbeingSaveGroup");
                });
                return false;
            }],
            ["Escape steps back out of a nested step before it closes the sheet", () => {
                const form = root.open("wellbeingGroupEditor");
                if (!form) { ui.click("wellbeingMergedGroup"); return false; }
                if (!form.opened) return false;
                form.leaving = form.group.members[1];
                ui.press(Qt.Key_Escape);
                ui.expect(form.visible && form.leaving === null, "Escape did not return to the group");
                form.leaving = form.group.members[1];
                ui.click("wellbeingSaveGroup");
            }],
            ["separating a member restores both apps", () => {
                if (root.page.groups.length !== 0 || !root.settled()) return false;
                root.page.view = "all";
                return ui.shows("160 apps");
            }],
            // ===== Devices =====
            ["saved devices are grouped, and new hardware is announced", () => {
                if (root.view.currentSection !== "manageDevices") { ui.click("digitalActivityPage_manageDevices"); return false; }
                if (!root.page.catalog.devices.length) return false;
                ui.equal(["keyboard", "mouse", "touchpad"].map(kind => root.devices(kind).length), [1, 1, 1], "Saved devices");
                ui.expect(ui.shows("2 new"), "Detected hardware is not announced: " + ui.named("digitalActivityAddDevice").text);
                root.mouse = root.devices("mouse")[0].id;
            }],
            ["a detected device is added under its own name, and the next one is offered", () => {
                const form = root.open("digitalActivityDeviceSheet");
                if (root.devices("mouse").length === 2) {
                    if (form && ui.once("leave the next one", () => { ui.equal([form.detection.name, form.cancelText], ["Pending Bluetooth mouse", "Done"], "Next device"); form.close(); })) return false;
                    return !form;
                }
                if (!form) { ui.once("open add", () => ui.click("digitalActivityAddDevice")); return false; }
                if (!form.opened) return false;
                ui.once("add device", () => {
                    ui.expect(!ui.named("digitalActivityDeviceConfirm").enabled, "Add is on before a device is chosen");
                    ui.click(ui.all("digitalActivityDetection").find(item => item.text === "Spare receiver"));
                    ui.named("digitalActivityDeviceName").text = "Travel mouse";
                    ui.click("digitalActivityDeviceConfirm");
                });
                return false;
            }],
            ["a rename is saved with Enter", () => {
                if (root.devices("mouse").some(device => device.name === "Desk mouse")) return !root.open("digitalActivityDeviceSheet");
                const form = root.open("digitalActivityDeviceSheet");
                if (!form) { if (root.row("Fixture USB mouse")) ui.once("open mouse", () => ui.click(root.row("Fixture USB mouse"))); return false; }
                if (!form.opened) return false;
                ui.once("rename device", () => {
                    ui.named("digitalActivityDeviceName").text = "";
                    ui.type(ui.named("digitalActivityDeviceName"), "Desk mouse");
                    ui.press(Qt.Key_Return);
                });
                return false;
            }],
            ["two devices become one with two pieces of hardware", () => {
                const form = root.open("digitalActivityDeviceSheet"), saved = root.page.catalog.devices.find(device => device.id === root.mouse || device.name === "Desk mouse");
                if (root.devices("mouse").length === 1) { ui.equal(saved.identities.length, 2, "Linked hardware"); return form?.step === "edit"; }
                if (!form) { if (root.row("Desk mouse")) ui.once("open desk mouse", () => ui.click(root.row("Desk mouse"))); return false; }
                if (!form.opened) return false;
                if (form.step === "edit") { ui.once("ask to combine", () => ui.click("digitalActivityDeviceMerge")); return false; }
                ui.once("combine devices", () => { ui.click("digitalActivityMergeCandidate"); ui.click("digitalActivityDeviceConfirm"); });
                return false;
            }],
            ["and separate again", () => {
                const form = root.open("digitalActivityDeviceSheet");
                if (root.devices("mouse").length === 2) { form?.close(); return true; }
                ui.once("separate device", () => {
                    form.hardwareId = form.device.identities.find(item => item.name === "Spare receiver").id;
                    form.show("separate");
                    ui.named("digitalActivityDeviceName").text = "Travel mouse";
                    ui.click("digitalActivityDeviceConfirm");
                });
                return false;
            }],
            ["new hardware can go on with the history of a saved device", () => {
                const form = root.open("digitalActivityDeviceSheet"), desk = root.devices("mouse").find(device => device.name === "Desk mouse");
                if (desk.identities.length === 2) return !form;
                if (!form) { if (root.settled()) ui.once("open add again", () => ui.click("digitalActivityAddDevice")); return false; }
                if (!form.opened) return false;
                ui.once("continue device", () => {
                    ui.click(ui.all("digitalActivityDetection").find(item => item.text === "Pending Bluetooth mouse"));
                    ui.expect(ui.named("digitalActivityNewDevice").chosen && ui.named("digitalActivityDeviceName"), "Another name was taken for the same device");
                    ui.click(ui.all("digitalActivityKnownDevice").find(item => item.text === "Desk mouse"));
                    ui.expect(!ui.named("digitalActivityDeviceName"), "A saved device is asked for its name again");
                    ui.click("digitalActivityDeviceConfirm");
                });
                return false;
            }],
            ["deleting asks first and can be left", () => {
                const form = root.open("digitalActivityDeviceSheet");
                if (root.devices("mouse").length === 1) return !form;
                if (!form) { if (root.row("Travel mouse")) ui.once("open travel mouse", () => ui.click(root.row("Travel mouse"))); return false; }
                if (!form.opened) return false;
                ui.once("delete device", () => {
                    ui.click("digitalActivityDeviceDelete");
                    ui.expect(form.step === "delete" && form.device.name === "Travel mouse" && ui.shows("“Travel mouse”"), "The question does not name the device");
                    ui.press(Qt.Key_Escape);
                    ui.equal(form.step, "edit", "Step after Escape");
                    ui.click("digitalActivityDeviceDelete");
                    ui.click("digitalActivityDeviceConfirm");
                });
                return false;
            }],
            ["a device's activity opens with a way back to it", () => {
                if (root.view.currentSection === "manageDevices") { if (root.row("Desk mouse")) ui.once("open activity", () => ui.click(ui.named("digitalActivityDeviceActivity", root.row("Desk mouse")))); return false; }
                if (!root.page?.report?.metrics || root.page.report.metrics.clicks !== 108) return false;
                ui.equal(root.view.backDestination, "Back to device", "Back target");
                ui.expect(ui.named("digitalActivityMouseIllustration") && !ui.named("digitalActivityTrackpadIllustration"), "The drawing does not fit the device");
                ui.press(Qt.Key_Escape);
                ui.equal(root.view.currentSection, "manageDevices", "Page after Escape");
            }],
            // ===== Settings =====
            ["settings switch tracking and its interval at once", () => {
                if (root.view.currentSection !== "settings") { ui.click("digitalActivityPage_settings"); return false; }
                const toggle = ui.named("deviceTrackingToggle");
                if (!toggle || !root.settled()) return false;
                toggle.toggled(false);
                ui.equal(daemon.keyboardTracking, false, "Tracking after switching off");
                ui.expect(ui.shows("Paused", ui.named("activityTrackingRow")), "The pause is not named");
                toggle.toggled(true);
                ui.choose("keyboardRefreshInterval", "30");
                ui.equal(daemon.keyboardInterval, 30, "Interval");
            }],
            ["changes read as the chosen style at once", () => {
                const row = ui.named("settingsChanges"), labels = () => ui.all("digitalActivityChange", row).map(badge => badge.label);
                ui.equal(labels(), ["45%", "20%"], "Percentages");
                ui.named("changeStyle", row).chosen("multiple");
                ui.equal([daemon.changeStyle, labels()], ["multiple", ["1.45×", "0.80×"]], "Multipliers");
            }],
            ["a running period can meet all of the one before", () => {
                const mode = () => daemon.todaySnapshot?.comparison_basis?.mode;
                if (daemon.compareWith === "point") {
                    ui.expect(mode() && mode() !== "whole", "Today starts with " + mode());
                    ui.named("compareWith").chosen("whole");
                    return false;
                }
                return mode() === "whole" ? undefined : false;
            }],
            ["the archive names its size and age", () => ui.shows("since ") ? undefined : false],
            ["export asks for its days, then writes the file", () => {
                if (ui.shows("Saved: ", ui.named("digitalActivitySettings"))) return true;
                const form = root.open("archiveExportSheet");
                if (root.accept(root.folder + "/usage.csv")) return false;
                if (!form && !ui.named("archiveExport").enabled) return false;
                if (!form) { ui.click("archiveExport"); return false; }
                if (!form.opened) return false;
                if (form.selection.kind !== "day") { ui.click(ui.matching(ui.named("archiveExportPeriod"), item => item.modelData?.value === "day")[0]); return false; }
                ui.click("archiveExportCsv");
                return false;
            }],
            ["a backup is saved, and its age is shown", () => {
                const text = ui.texts(ui.named("digitalActivitySettings"));
                if (text.filter(line => line.startsWith("Saved: ")).length === 2) return root.settled();
                if (root.accept(root.folder + "/backup.json") || !root.settled() || !ui.named("archiveSaveBackup").enabled) return false;
                ui.once("arrange tiles", () => SettingsData.set("dashOptions", {[root.tiles]: {widgets: [{id: "topApps", w: 2, h: 4, col: 2, row: 0}], panelRows: 4}, media: {animatedArt: true}}));
                ui.click("archiveSaveBackup");
                return false;
            }],
            ["a file that is no backup is refused with a way to another one", () => {
                const form = root.open("archiveRestoreSheet");
                if (ui.done.includes("refused")) return root.accept(root.folder + "/backup.json") ? undefined : false;
                if (!form) {
                    if (root.accept(root.folder + "/usage.csv")) return false;
                    if (ui.named("archiveRestoreBackup").enabled) ui.once("choose a wrong file", () => ui.click("archiveRestoreBackup"));
                    return false;
                }
                if (!form.opened || !ui.named("archiveOtherBackup")) return false;
                ui.expect(ui.shows("not a Digital Activity backup"), "The reason is missing: " + ui.texts(ui.named("archiveOtherBackup").parent));
                ui.expect(!ui.named("archiveConfirm").enabled, "A file that is no backup can be restored");
                ui.once("refused", () => ui.click("archiveOtherBackup"));
                return false;
            }],
            ["a backup shows what it holds beside what is recorded now", () => {
                const form = root.open("archiveRestoreSheet");
                if (!form?.opened || !form.seen) return false;
                ui.expect(ui.shows("backup.json") && ui.texts(ui.named("archiveBackupAge"))[0].startsWith("Saved "), "File or age is missing");
                const table = ui.texts(ui.named("archiveBackupContents"));
                // A row lists its figures, then its icon and its name.
                ui.equal(["Screen time", "Key presses", "Clicks"].map(name => table.slice(table.indexOf(name) - 3, table.indexOf(name) - 1)), [["1h 20m", "1h 20m"], ["6", "6"], ["213", "213"]], "Both sides");
                // The recorders keep running, so a slow computer may have more by now; then the button has to warn.
                const {backup, archive} = form.seen, grown = Object.keys(archive.totals).filter(id => (archive.totals[id] ?? 0) > (backup.totals[id] ?? 0));
                ui.expect(grown.length || !form.loses, "The button warns although nothing is lost");
                ui.expect(grown.every(id => id === "network"), "Recorded since the backup: " + grown);
                // Changed after the backup was saved; the restore must bring them back.
                daemon.setKeyboardInterval(5);
                daemon.setChangeStyle("percent");
                daemon.setCompareWith("point");
                SettingsData.set("dashOptions", {media: {animatedArt: false}});
                ui.click("archiveConfirm");
            }],
            ["the restore brings back the settings and leaves DMS's own alone", () => {
                if (!ui.texts(ui.named("digitalActivitySettings")).includes("Restored")) return false;
                ui.equal([daemon.keyboardInterval, daemon.changeStyle, daemon.compareWith], [30, "multiple", "whole"], "Interval, style of changes and what they meet");
                ui.equal([SettingsData.dashOptions[root.tiles]?.widgets[0].id, SettingsData.dashOptions[root.tiles]?.panelRows, SettingsData.dashOptions.media.animatedArt], ["topApps", 4, false], "Tiles");
            }],
            ["undo offers the archive from before the restore, and leaving it changes nothing", () => {
                const form = root.open("archiveRestoreSheet");
                if (ui.done.includes("left undo")) return !form;
                if (!form) { ui.once("undo", () => ui.click("archiveUndoRestore")); return false; }
                if (!form.opened || !form.seen) return false;
                ui.expect(ui.shows("before-restore-"), "The archive from before is not named");
                ui.once("left undo", () => ui.press(Qt.Key_Escape));
                return false;
            }],
            ["older safety copies are listed and deleted, and the newest stays", () => {
                const row = ui.matching(ui.named("digitalActivitySettings"), item => item.operation === "copies_delete")[0], form = root.open("archiveCopiesSheet");
                if (ui.done.includes("deleted copies")) return ui.shows("2 deleted, the newest stays");
                if (!row || !root.settled()) return false;
                if (!form) { ui.expect(ui.shows("3 from updates and restores", row), "Copies: " + ui.texts(row)); ui.named("archiveCopies").clicked(); return false; }
                if (!form.opened) return false;
                ui.once("deleted copies", () => ui.click("archiveCopiesDelete"));
                return false;
            }],
            ["deleting everything needs its own confirmation", () => {
                const question = root.open("archiveConfirmation");
                if (ui.shows("Everything was deleted")) return root.settled();
                if (!root.settled()) return false;
                if (!question) { ui.named("archiveDelete").clicked(); return false; }
                ui.expect(ui.shows("Save a backup first"), "No way to save first");
                ui.click("archiveConfirm");
                return false;
            }],
            ["the emptied archive leaves calm pages behind", () => {
                root.view.navigate("manageDevices");
                return ui.named("digitalActivityNoDevices") ? undefined : false;
            }]
        ]
    }
}
