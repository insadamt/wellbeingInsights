// The keyboard, pointing and screen pages with one mouse and one screen: figures, measures, the device filter, the DPI
// sheet and the map of the screen. Depends on UiSteps.qml and the archive check_peripheral_ui.py writes.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common
import "Plugin" as Plugin

ShellRoot {
    id: root
    readonly property var view: ui.matching(daemon.independentWindow?.contentItem ?? null, item => typeof item.queryKey === "string")[0] ?? null
    readonly property var page: view?.page ?? null
    readonly property var report: page?.report ?? null
    function settled() { return !daemon.busy && daemon.pending.length === 0; }
    function open(name) { return ui.sheets(root.view).find(item => item.objectName === name && item.visible) ?? null; }

    QtObject {
        id: service
        property var controller: null
        signal pluginDataChanged(string pluginId)
        function loadPluginData(plugin, key, fallback) { return key === "keyboardTracking" ? false : fallback; }
        function savePluginData() {}
        function setGlobalVar(id, name, value) { controller = value; }
        function getGlobalVar(id, name, fallback) { return controller ?? fallback; }
    }
    Plugin.InsightsDaemon { id: daemon; pluginId: "wellbeingInsights"; pluginService: service }
    Component.onCompleted: { Style.theme = Theme; Style.settings = SettingsData; daemon.openWindow("", "screens"); }

    UiSteps {
        id: ui
        check: "PERIPHERAL_UI"
        scope: root.view?.Window.window?.contentItem ?? null
        onFinished: passed => Qt.exit(passed ? 0 : 1)
        steps: [
            ["screens show their figures and say that tracking is paused", () => {
                if (root.view?.currentSection !== "screens" || !root.report) return false;
                ui.equal([root.report.metrics.clicks, root.report.metrics.pixels], [1, 50], "Measures");
                ui.expect(ui.shows("Device tracking is paused") && ui.shows("Resume"), "The pause and its way out are missing");
            }],
            ["the screen map finds the clicked place and changes what it shows", () => {
                const map = ui.named("digitalActivityScreenHeatmap");
                ui.equal(map.values.reduce((found, value, index) => value > 0 ? found.concat(index) : found, []), [20], "Clicked place");
                ui.click(ui.matching(ui.named("digitalActivityHeatmapMetric"), item => item.modelData?.value === "movement")[0]);
                ui.equal(map.values[20], 50, "Movement at the same place");
            }],
            ["the pointing page counts every button", () => {
                if (root.view.currentSection !== "pointing") { ui.click("digitalActivityPage_pointing"); return false; }
                if (!root.report?.metrics) return false;
                ui.equal(ui.named("digitalActivityPeripheralSummary").value, "3", "Clicks");
                ui.expect(ui.shows("Button 284", ui.named("digitalActivityPointingButtons")), "An unusual button was lost: " + ui.texts(ui.named("digitalActivityPointingButtons")));
                ui.expect(ui.named("digitalActivityMouseIllustration"), "No drawing of the mouse");
            }],
            ["a new DPI corrects the distance already recorded", () => {
                const form = root.open("digitalActivityDpiSheet"), before = 800 / 800 * 0.0254;
                if (Math.abs(root.report.metrics.distance - before / 2) < 1e-6) return !form;
                if (!form) { ui.expect(Math.abs(root.report.metrics.distance - before) < 1e-6, "Distance at 800 DPI: " + root.report.metrics.distance); ui.once("dpi", () => ui.click("digitalActivityDpiButton")); return false; }
                if (!form.opened) return false;
                ui.once("set dpi", () => { ui.click(ui.matching(form.contentItem, item => item.text === "1600" && typeof item.clicked === "function")[0]); form.submit(); });
                return false;
            }],
            ["a device without records reads as missing, not as zero", () => {
                if (root.view.currentSection !== "keyboard") { ui.click("digitalActivityPage_keyboard"); return false; }
                if (!root.settled() || !root.page.live) return false;
                ui.equal(ui.named("digitalActivityKeyboardSummary").value, "—", "Key presses without a record");
                ui.expect(ui.shows("Nothing recorded in this period"), "The empty chart does not say so");
            }]
        ]
    }
}
