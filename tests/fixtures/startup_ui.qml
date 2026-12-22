// The way through the app with the real daemon, archive and dashboard: tiles, opening the window, the shared period,
// the overview, screen time, one app, the calendar, narrow windows and closing. Depends on UiSteps.qml and the seeded
// archive of check_startup_ui.py; never on the live shell.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Common
import "Plugin" as Plugin

ShellRoot {
    id: root
    readonly property string today: Qt.formatDateTime(new Date(), "yyyy-MM-dd")
    readonly property var window: daemon.independentWindow
    readonly property var view: ui.matching(window?.contentItem ?? null, item => typeof item.queryKey === "string")[0] ?? null
    readonly property var page: view?.page ?? null
    readonly property var grid: ui.named("wellbeingDashboardGrid", dashboard)
    property bool reopened: false
    // Pages already looked at in the narrow window.
    property var walk: []
    // Window widths still to be walked: icons only, filters below the period, and the first with a full sidebar.
    property var widths: [430, 640, 760, 880]
    property int routes: 0
    // Changes seen on the pages of the narrow window.
    property int changes: 0
    // Every change on screen that has a size; "same" and "new" read alike in both styles.
    function sizes(within) { return ui.all("digitalActivityChange", within).map(badge => badge.label).filter(text => !["", "same", "new"].includes(text)); }
    function lines() { return ui.named("wellbeingOverview"); }
    // Whether the report shown was already there at the last tick.
    property bool rested: false
    function settled() { return !daemon.busy && daemon.pending.length === 0; }

    QtObject {
        id: service
        property var controller: null
        property string savedMetric: "screen_time"
        signal pluginDataChanged(string pluginId)
        function loadPluginData(id, key, fallback) { return key === "metric" ? savedMetric : fallback; }
        function savePluginData(id, key, value) { if (key === "metric") savedMetric = value; SettingsData.setPluginSetting(id, key, value); }
        function setGlobalVar(id, name, value) { controller = value; }
        function getGlobalVar(id, name, fallback) { return controller ?? fallback; }
        function loadPluginState(id, key, fallback) { throw new Error("The period must not be restored"); }
        function savePluginState(id, key, value) { throw new Error("The period must not be saved"); }
    }
    Plugin.InsightsDaemon { id: daemon; pluginId: "wellbeingInsights"; pluginService: service }
    FloatingWindow {
        visible: true
        implicitWidth: 860
        implicitHeight: 900
        Plugin.InsightsTab { id: dashboard; width: 840; height: 640; pluginId: "wellbeingInsights"; pluginService: service; live: true }
        Plugin.InsightsCard { id: card; y: 660; width: 280; height: 210; pluginId: "wellbeingInsights"; pluginService: service; live: true }
    }
    Component.onCompleted: { Style.theme = Theme; Style.settings = SettingsData; }

    UiSteps {
        id: ui
        check: "STARTUP_UI"
        scope: root.view
        onFinished: passed => Qt.exit(passed ? 0 : 1)
        steps: [
            // ===== Dashboard =====
            ["the dashboard shows today without creating the window", () => {
                const apps = ui.named("wellbeingTodayApps", dashboard), week = ui.named("wellbeingWeeklyWidget", dashboard);
                if (!daemon.todaySnapshot || apps?.count !== 160 || week?.days.length !== 7 || !ui.named("digitalActivityTracks", dashboard)?.report) return false;
                ui.expect(!daemon.windowCreated, "The full window was created before it was needed");
                ui.equal(root.grid.widgets.map(item => item.id), ["tracks", "topApps", "weeklyActivity"], "Default tiles");
                ui.equal(root.grid.addable.length, 8, "Tiles on offer");
                ui.equal(ui.all("digitalActivityTrack_screen", dashboard).length + ui.all("digitalActivityTrack_ai", dashboard).length, 2, "Tracks");
                ui.expect(ui.shows("26m", card) && ui.texts(card).filter(text => text === "10s").length >= 3, "The overview card lacks the total or its top apps: " + ui.texts(card));
            }],
            ["added tiles count their own measure", () => {
                if (root.grid.widgets.length === 3) root.grid.save(root.grid.widgets.concat(["screenTime", "todayTotal", "appSwitches", "keys", "clicks", "aiTokens", "comparison"].map(id => ({id: id}))));
                const openings = ui.named("wellbeingMetricWidget_openings", dashboard), switches = ui.named("wellbeingMetricWidget_switches", dashboard);
                const keys = ui.named("wellbeingTrackWidget_keyboard", dashboard), clicks = ui.named("wellbeingTrackWidget_pointing", dashboard);
                if (!openings?.report || !switches?.report || !keys?.known || !clicks?.known) return false;
                ui.equal([openings.value, switches.value, keys.value, clicks.value], ["3", "3", "6", "123"], "Tile figures");
                ui.equal(ui.named("wellbeingTrackWidget_ai", dashboard).value, "—", "A source without records is not zero");
                ui.expect(ui.named("wellbeingComparisonWidget", dashboard), "Comparison tile missing");
            }],
            ["every change on the dashboard and the card follows the chosen style at once", () => {
                const shown = () => [dashboard, card].map(place => root.sizes(place)), before = shown();
                if (before.some(place => place.length === 0)) return false;
                ui.expect(before.every(place => place.every(text => text.endsWith("%"))), "Percentages: " + JSON.stringify(before));
                daemon.setChangeStyle("multiple");
                const after = shown();
                ui.equal(after.map(place => place.length), before.map(place => place.length), "Badges");
                ui.expect(after.every(place => place.every(text => text.endsWith("×"))), "Multipliers: " + JSON.stringify(after));
            }],
            ["top apps follow their own options", () => {
                const top = ui.named("wellbeingTopAppsWidget", dashboard);
                if (top.metric === "screen_time") root.grid.save(root.grid.widgets.map(item => item.id === "topApps" ? Object.assign({}, item, {metric: "openings"}) : item));
                const cache = ui.named("wellbeingAppPages", ui.named("wellbeingTopAppsWidget", dashboard)) ?? null;
                if (top.report?.metric !== "openings" || ui.named("wellbeingTodayApps", dashboard).count !== 2) return false;
                ui.expect(daemon.metric === "screen_time", "A tile changed the measure of the app");
                root.grid.resetWidgets();
                ui.equal(root.grid.widgets.length, 3, "Reset tiles");
            }],
            // ===== Opening =====
            ["a track opens its own page", () => {
                if (!root.view) { if (!daemon.windowRequested) ui.click(ui.named("digitalActivityTrack_keyboard", dashboard)); return false; }
                if (root.view.currentSection !== "keyboard" || !root.page?.report) return false;
                ui.equal(ui.named("digitalActivityPageTitle").text, "Keyboard", "Title");
            }],
            ["asking for an app opens it, and back returns to the overview", () => {
                if (root.view.currentSection === "keyboard") daemon.openWindow("app0");
                if (!root.page?.detailReport) return false;
                ui.equal(ui.named("digitalActivityPageTitle").text, "Test Editor", "App title");
                ui.equal(root.view.backDestination, "Back to Overview", "Back target");
                ui.press(Qt.Key_Escape);
                ui.equal(root.view.currentSection, "overview", "Page after Escape");
            }],
            // ===== Overview =====
            ["the overview reads every source at one moment", () => {
                const board = ui.named("digitalActivityTracks"), pointer = ui.named("digitalActivityScrubber");
                if (!board?.report || !root.page.live) return false;
                ui.equal(root.view.selection, {kind: "day", anchor: root.today}, "Opening period");
                const screen = ui.named("digitalActivityTrack_screen"), live = board.liveToday;
                ui.expect(screen.fair && screen.shownPast === 60 && ui.shows("from 1m", screen), "Today does not meet yesterday at this time: " + ui.texts(screen));
                board.liveToday = Object.assign({}, live, {comparison_basis: {mode: "full_partial"}, previous: Object.assign({}, live.previous, {total: 1600})});
                ui.expect(!screen.fair && ui.shows("26m yesterday", screen), "A whole day passes for the same part of it: " + ui.texts(screen));
                board.liveToday = Qt.binding(() => root.page?.liveToday ?? null);
                ui.hover(pointer, pointer.width * 12.5 / 24, 20);
                ui.equal(board.marked, 12, "Marked hour");
                ui.expect(ui.shows("12:00 – 13:00", board), "The marked hour is not named: " + ui.texts(board));
                ui.expect(ui.named("digitalActivityTrack_keyboard").shownValue === 6, "The keyboard track does not read the marked hour");
                ui.hover(ui.named("digitalActivityPageTitle"), 2, 2);
                ui.equal(board.marked, -1, "Mark after leaving");
            }],
            ["letters and brackets move the period, and text fields keep their letters", () => {
                ui.press(Qt.Key_W);
                ui.equal(root.view.selection.kind, "week", "After W");
                ui.press(Qt.Key_BracketLeft);
                ui.expect(root.view.selection.anchor < root.today, "[ did not step back");
                ui.press(Qt.Key_T);
                ui.equal(root.view.selection, {kind: "week", anchor: root.today}, "After T");
                ui.press(Qt.Key_D);
            }],
            // ===== Screen time =====
            ["the sidebar opens screen time with every app", () => {
                if (root.view.currentSection === "overview") ui.click("digitalActivityPage_insights");
                if (root.lines()?.count !== 160 || !root.settled()) return false;
                ui.expect(ui.named("digitalActivitySidebarMarker"), "The current page is not marked");
                ui.equal(ui.named("wellbeingOverviewSummary").value, "26m", "Screen time");
                ui.expect(ui.shows("vs 1m by this time yesterday"), "Screen time is not compared at this time of day");
                ui.equal(root.lines().columnWidths.showsChange, false, "Apps are compared with a whole day while today is running");
            }],
            ["a finished day compares its apps again", () => {
                if (root.view.selection.anchor === root.today) { ui.press(Qt.Key_BracketLeft); return false; }
                if (root.lines()?.report?.current.start !== root.view.selection.anchor || !root.settled()) return false;
                ui.equal(root.lines().columnWidths.showsChange, true, "Yesterday's apps are not compared with the day before");
                ui.press(Qt.Key_T);
            }],
            ["today is back before the search", () => root.lines()?.report?.current.start === root.today && root.settled()],
            ["search narrows the list, Enter opens the match, Escape clears step by step", () => {
                const field = ui.named("wellbeingUsageSearch");
                if (field.text === "") { ui.press(Qt.Key_F, Qt.ControlModifier); ui.type(field, "editor test"); }
                if (root.lines().count !== 2) return false;
                ui.equal(root.view.selection.kind, "day", "Typing must not change the period");
                ui.press(Qt.Key_Return);
                ui.expect(root.page.detailsOpen, "Enter did not open the first match");
                ui.press(Qt.Key_Escape);
                ui.equal([root.page.detailsOpen, ui.named("wellbeingUsageSearch").text], [false, "editor test"], "List after Back");
                ui.press(Qt.Key_Escape);
                ui.equal(ui.named("wellbeingUsageSearch").text, "", "Search after Escape");
            }],
            ["the measure changes everywhere and is remembered", () => {
                if (daemon.metric === "screen_time") ui.choose("digitalActivityMetric", "openings");
                if (root.lines()?.count !== 2 || ui.named("wellbeingOverviewSummary").value !== "3") return false;
                ui.equal(service.savedMetric, "openings", "Saved measure");
                ui.choose("digitalActivityMetric", "screen_time");
            }],
            // ===== Period =====
            ["the calendar chooses in one click and Escape leaves it", () => {
                if (!root.settled()) return false;
                ui.click("wellbeingPeriodDate");
                ui.expect(root.view.periodBar.pickerOpen || root.view.periodBar.pickerCreated, "The calendar did not open");
                root.view.handleEscape();
                ui.equal(root.view.selection.kind, "day", "Period after Escape");
            }],
            ["a month draws its chart, and a bar opens its day", () => {
                if (root.view.selection.kind === "day") {
                    ui.click("digitalActivityPeriod_month");
                    ui.equal(ui.named("wellbeingOverviewSummary").label, "Screen time today", "Heading over figures that are still today's");
                }
                const chart = ui.named("wellbeingUsageChart");
                if (!chart || root.lines()?.report?.period !== "month") return false;
                ui.equal(ui.named("wellbeingOverviewSummary").label, "Screen time this month", "Heading over the month's figures");
                chart.activated(chart.keys.indexOf(root.today));
                ui.equal(root.view.selection, {kind: "day", anchor: root.today}, "Period of the bar");
            }],
            // ===== Every page, every width =====
            ["Ctrl+Tab walks the pages in the sidebar's order", () => {
                ui.press(Qt.Key_Tab, Qt.ControlModifier);
                ui.equal(root.view.currentSection, "apps", "Next page");
            }],
            ["narrow and medium windows keep every page inside them", () => {
                const frame = root.window.contentItem.Window.window, wanted = root.widths[0];
                if (frame.width !== wanted) { frame.width = wanted; root.walk = []; return false; }
                if (Math.abs(root.view.width - wanted) > 10) return false;
                ui.expect(wanted > 800 || root.view.compact, "The sidebar kept its labels");
                // One page at a time, looked at a tick after its report is there: rows made for it are placed on the next frame.
                if (!root.settled() || !root.rested) { root.rested = root.settled(); return false; }
                root.rested = false;
                const pages = ["overview", "insights", "apps", "keyboard", "pointing", "screens", "manageDevices", "networkOverview", "networkInterfaces", "networkConnections", "networkHistory", "aiOverview", "aiAgents", "aiModels", "aiAccounts", "settings"];
                if (root.walk.length) {
                    ui.equal(ui.overflowing(root.view), [], "Text outside the window on " + root.view.currentSection + " at " + wanted);
                    ui.equal(root.sizes(root.view).filter(text => !text.endsWith("×")), [], "Changes in the other style on " + root.view.currentSection);
                    root.changes += root.sizes(root.view).length;
                }
                if (root.walk.length === pages.length && root.widths.length > 1) { root.widths = root.widths.slice(1); return false; }
                if (root.walk.length === pages.length) {
                    ui.expect(root.changes >= 12, "Only " + root.changes + " changes were seen on all pages");
                    daemon.setChangeStyle("percent");
                    frame.width = 1090;
                    return true;
                }
                root.view.navigate(pages[root.walk.length]);
                ui.equal(root.view.currentSection, pages[root.walk.length], "Page");
                root.walk = root.walk.concat(root.view.currentSection);
                // Sixteen pages on a busy machine outlast one step's patience, so each page gets its own.
                ui.since = Date.now();
                return false;
            }],
            // ===== Asked for again =====
            ["an open window goes to the page it is asked for, out of a search too", () => {
                const [from, to] = [["insights", "apps"], ["apps", "networkConnections"], ["networkConnections", "manageDevices"], ["manageDevices", "insights"]][root.routes] ?? [];
                if (!from) return true;
                if (!root.settled()) return false;
                root.view.navigate(from);
                const left = root.page;
                // Few devices need no search box, but the page still has to forget what was searched.
                if (left.searchField) ui.type(left.searchField, "zz"); else left.search = "zz";
                ui.equal(left.search, "zz", "Search on " + from);
                daemon.openWindow("", to);
                ui.equal(root.view.currentSection, to, "Page asked for from " + from);
                ui.equal(left.search, "", "Search left behind on " + from);
                root.routes++;
                return false;
            }],
            ["a minimised window comes back on the page it is asked for", () => {
                root.view.navigate("insights");
                root.window.minimized = true;
                daemon.openWindow("", "apps");
                ui.equal([root.window.minimized, root.view.live, root.view.currentSection], [false, true, "apps"], "Window");
            }],
            // ===== Leaving =====
            ["a minimised window stops asking, and closing releases it", () => {
                root.window.minimized = true;
                ui.expect(!root.view.live && !root.page.live, "A minimised window stayed live");
                root.window.minimized = false;
                ui.expect(root.view.live, "A restored window stayed asleep");
                daemon.closeWindow();
            }],
            ["reopening starts on today's overview again", () => {
                if (!root.reopened) { if (root.window || daemon.windowCreated) return false; root.reopened = true; daemon.openWindow(); return false; }
                // Keys reach a window only once the system has made it the active one, as for a person.
                if (!root.view?.live || !root.page || !root.view.Window.active) return false;
                ui.equal([root.view.currentSection, root.view.selection.kind], ["overview", "day"], "Start");
                // The first page must take keys at once, not only after another page was visited.
                ui.press(Qt.Key_M);
                ui.equal(root.view.selection.kind, "month", "After M on the first page");
            }]
        ]
    }
}
