// Isolated real-daemon checks for compact dashboard, window lifecycle, paging, grouping and bounded chart surfaces.
import "DeviceSetupChecks.js" as DeviceChecks
import QtQuick
import QtTest as QtTesting
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Common
import qs.DCommon.Widgets
import "Plugin" as Plugin
import "Plugin/ui/v2_0_0_dev_19" as UI

ShellRoot {
    id: root
    QtTesting.TestEvent { id: keyEvents }
    function typeSearch(field, value) {
        for (const character of value) {
            if (!field.getActiveFocus()) throw new Error("Focus was lost before key " + character + " in " + field.objectName);
            keyEvents.keyClickChar(character, Qt.NoModifier, 0);
        }
        if (!field.getActiveFocus()) throw new Error("Focus was lost after typing in " + field.objectName);
    }
    property int stage: 0
    property var view: null
    property var manager: null
    property var apps: null
    property var archiveControls: null
    property bool checkedSuggestionBack: false
    property bool checkedPagination: false
    property bool checkedSourceFilter: false
    property string testedIcon: ""
    property int iconChecks: 0
    property string syncBeforeCatalog: ""
    property string selectedMergeIcon: ""
    property var continuityPanel: null
    property real retainedDetailY: 0
    property var savedWindow: null
    readonly property string today: Qt.formatDateTime(new Date(), "yyyy-MM-dd")
    QtObject {
        id: service
        property var controller: null
        property string savedMetric: "screen_time"
        function loadPluginData(id, key, fallback) { return key === "metric" ? savedMetric : fallback; }
        function savePluginData(id, key, value) { if (key === "metric") savedMetric = value; }
        signal pluginDataChanged(string pluginId)
        function setGlobalVar(id, name, value) { controller = value; }
        function getGlobalVar(id, name, fallback) { return controller ?? fallback; }
        function loadPluginState(id, key, fallback) { throw new Error("Period preferences must not be restored"); }
        function savePluginState(id, key, value) { throw new Error("Period preferences must not be saved"); }
    }
    QtObject {
        id: trackingFixture
        property bool keyboardTracking: true
        property int keyboardInterval: 60
        property string keyboardState: "tracking"
        property string pointingState: "tracking"
        function setKeyboardTracking(value) { keyboardTracking = value; }
        function setKeyboardInterval(value) { keyboardInterval = value; }
    }
    Plugin.InsightsDaemon { id: daemon; pluginId: "wellbeingInsights"; pluginService: service }
    FloatingWindow {
        visible: true; implicitWidth: 680; implicitHeight: 700
        UI.DeltaBadge { id: badgeFixture; visible: false; period: "week" }
        UI.StatisticsCards { id: metricFixture; width: 690; visible: false }
        AppIconRenderer { id: iconRenderer; iconValue: root.testedIcon; iconSize: 24; opacity: 0 }
        Plugin.InsightsTab { id: dashboard; anchors.fill: parent; pluginId: "wellbeingInsights"; pluginService: service; live: true }
        Plugin.InsightsCard { id: dashboardCard; anchors.bottom: parent.bottom; width: 210; height: 140; pluginId: "wellbeingInsights"; pluginService: service }
    }
    Loader {
        id: settingsWindow
        active: false
        sourceComponent: FloatingWindow {
            visible: true; implicitWidth: 500; implicitHeight: 600
            UI.DataControls { anchors.top: parent.top; width: parent.width; controller: daemon }
        }
    }
    Component.onCompleted: { Style.theme = Theme; Style.settings = SettingsData; }
    function locate(item, predicate) {
        if (!item) return null;
        if (predicate(item)) return item;
        for (const child of item.children || []) { const found = locate(child, predicate); if (found) return found; }
        return null;
    }
    function resizeDeviceFixture(width = 420) {
        daemon.independentWindow.contentItem.Window.window.width = width;
        Host.ownWindowDecorations = false;
    }
    function findView() { return locate(daemon.independentWindow?.contentItem, item => typeof item.queryKey === "string"); }
    function cache() { return locate(view, item => item.objectName === "wellbeingAppPages"); }
    function chart() { return locate(view, item => item.objectName === "wellbeingUsageChart"); }
    function navigation() { return locate(view, item => typeof item.openEditor === "function" && item.visible); }
    function assertToday() {
        if (view.selection.kind !== "day" || view.selection.anchor !== today || view.report?.current.start !== today || view.calendarCreated || chart())
            throw new Error("Window did not open on lightweight Today");
    }
    Timer {
        interval: 250; repeat: true; running: true
        onTriggered: {
            try {
                if (root.stage === 0) {
                    if (!daemon.todaySnapshot || daemon.busy || daemon.pending.length) return;
                    metricFixture.appMode = true;
                    metricFixture.report = {period: "month", metric: "screen_time",
                        current: {total: 27060, share: 5, average: 900, active_days: 7, calendar_days: 30, observed_days: 30}};
                    if (metricFixture.headlineEntries.length !== 2 || metricFixture.supportingEntries.length !== 3
                        || metricFixture.headlineEntries[1].ratio !== 0.05 || metricFixture.supportingEntries[2].ratio !== 7 / 30)
                        throw new Error("App stats tiering or progress ratio is wrong");
                    metricFixture.report = {period: "day", metric: "screen_time", current: {total: 260, share: 5}};
                    if (metricFixture.supportingEntries.length !== 0) throw new Error("Day created supporting stats");
                    metricFixture.appMode = false;
                    metricFixture.report = {period: "week", metric: "openings", current: {total: 29, observed_days: 2}};
                    if (metricFixture.headlineEntries.length !== 1 || metricFixture.supportingEntries.length !== 2)
                        throw new Error("Openings did not keep one headline");
                    badgeFixture.delta = {seconds: -71040, percent: -79.5};
                    if (badgeFixture.labelText !== "−79.5%" || badgeFixture.tooltipText !== "−19h 44m")
                        throw new Error("Badge did not separate percentage and exact change");
                    if (String(badgeFixture.ink) !== String(badgeFixture.decreaseColor))
                        throw new Error("Decrease did not use the configured decrease tone");
                    badgeFixture.delta = {seconds: 60, percent: 10};
                    if (String(badgeFixture.ink) !== String(badgeFixture.increaseColor))
                        throw new Error("Increase did not use the configured increase tone");
                    badgeFixture.delta = {seconds: 60, percent: null};
                    if (badgeFixture.labelText !== "No baseline" || badgeFixture.tooltipText !== "+1m" || badgeFixture.showTrend
                        || String(badgeFixture.ink) !== String(Theme.withAlpha(Theme.surfaceText, 0.62)))
                        throw new Error("Badge lost the exact change without a percentage baseline");
                    badgeFixture.delta = {seconds: 0, percent: 0};
                    if (badgeFixture.labelText !== "No change") throw new Error("Badge displayed a false change");
                    badgeFixture.delta = null;
                    if (badgeFixture.labelText !== "No comparison" || badgeFixture.tooltipText !== "") throw new Error("Badge treated missing data as zero");

                    if (daemon.independentWindow || daemon.windowCreated) throw new Error("Full window was preloaded");
                    const todayApps = root.locate(dashboard, item => item.objectName === "wellbeingTodayApps");
                    if (!todayApps || todayApps.count !== 160) return;
                    const widgetGrid = root.locate(dashboard, item => item.objectName === "wellbeingDashboardGrid");
                    const weekly = root.locate(dashboard, item => item.objectName === "wellbeingWeeklyWidget");
                    if (!weekly?.report || weekly.buckets.length !== 7) return;
                    if (widgetGrid.widgets.length !== 3 || widgetGrid.addable.length !== 3) throw new Error("Dashboard widget defaults are incorrect");
                    if (!widgetGrid.definitions.find(item => item.id === "topApps")?.options.length) throw new Error("Top apps has no sort option");
                    const topWidget = root.locate(dashboard, item => item.objectName === "wellbeingTopAppsWidget");
                    widgetGrid.save(widgetGrid.widgets.map(item => item.id === "topApps" ? Object.assign({}, item, {sort: "name"}) : item));
                    if (topWidget.sort !== "name") throw new Error("Top apps sort option did not reach the widget");
                    const topCache = root.locate(topWidget, item => item.objectName === "wellbeingAppPages");
                    if (topCache.row(0).name.localeCompare(topCache.row(1).name) > 0) throw new Error("Top apps did not sort by name");
                    widgetGrid.save(widgetGrid.widgets.filter(item => item.id !== "weeklyActivity"));
                    if (widgetGrid.addable.length !== 4) throw new Error("Removed widget is not addable");
                    widgetGrid.resetWidgets();
                    if (widgetGrid.widgets.length !== 3) throw new Error("Widget reset did not restore defaults");
                    if (root.locate(dashboard, item => item.objectName === "wellbeingUsageChart")) throw new Error("Dashboard created a chart");
                    const openButton = root.locate(dashboard, item => item.objectName === "wellbeingOpenInsights");
                    if (!openButton?.text || openButton.iconName !== "open_in_new" || openButton.y !== 0 || openButton.parent.y !== 0) throw new Error("Dashboard shortcut is not a labeled header action");
                    widgetGrid.save(widgetGrid.widgets.concat([{id: "screenTime"}, {id: "appSwitches"}, {id: "comparison"}]));
                    root.stage = 100;
                } else if (root.stage === 100) {
                    const screenTime = root.locate(dashboard, item => item.objectName === "wellbeingMetricWidget_screen_time");
                    const switches = root.locate(dashboard, item => item.objectName === "wellbeingMetricWidget_switches");
                    const openings = root.locate(dashboard, item => item.objectName === "wellbeingMetricWidget_openings");
                    const comparison = root.locate(dashboard, item => item.objectName === "wellbeingComparisonWidget");
                    if (!screenTime?.report || !switches?.report || !openings?.report || !comparison) return;
                    if (screenTime.report.metric !== "screen_time" || switches.report.metric !== "switches" || switches.report.current.total !== 3)
                        throw new Error("Independent metric widgets show the wrong report");
                    if (openings.report.metric !== "openings" || openings.report.current.total !== 3 || openings.showComparison)
                        throw new Error("Today total is not the independent openings count");
                    if (dashboardCard.report?.metric !== "screen_time" || dashboardCard.title !== "Screen time") throw new Error("Overview card did not use screen time");
                    const widgetGrid = root.locate(dashboard, item => item.objectName === "wellbeingDashboardGrid");
                    if (widgetGrid.widgets.length !== 6 || widgetGrid.addable.length !== 0) throw new Error("Additional widgets were not added");
                    widgetGrid.save(widgetGrid.widgets.map(item => item.id === "screenTime" ? Object.assign({}, item, {w: 1, h: 1}) : item));
                    const metricValue = root.locate(screenTime, item => item.objectName === "wellbeingMetricValue");
                    if (!metricValue || metricValue.height > metricValue.parent.parent.height) throw new Error("Metric value does not fit its smallest widget size");
                    if (metricValue.font.pixelSize <= Theme.fontSizeLarge) throw new Error("Compact metric value is too small");
                    const previewPath = Quickshell.env("WELLBEING_DASHBOARD_PREVIEW");
                    if (previewPath) dashboard.grabToImage(result => result.saveToFile(previewPath));
                    widgetGrid.save(widgetGrid.widgets.map(item => item.id === "topApps" ? Object.assign({}, item, {metric: "openings"}) : item));
                    root.stage = 101;
                } else if (root.stage === 101) {
                    const top = root.locate(dashboard, item => item.objectName === "wellbeingTopAppsWidget");
                    const cache = root.locate(top, item => item.objectName === "wellbeingAppPages");
                    if (top.metric !== "openings" || top.report?.metric !== "openings" || cache.total !== 2 || !cache.row(0)) return;
                    if (cache.row(0).seconds !== 2 || daemon.metric !== "screen_time") throw new Error("Top apps openings are not independent");
                    const widgetGrid = root.locate(dashboard, item => item.objectName === "wellbeingDashboardGrid");
                    widgetGrid.save(widgetGrid.widgets.map(item => item.id === "topApps" ? Object.assign({}, item, {metric: "switches"}) : item));
                    root.stage = 102;
                } else if (root.stage === 102) {
                    const top = root.locate(dashboard, item => item.objectName === "wellbeingTopAppsWidget");
                    const cache = root.locate(top, item => item.objectName === "wellbeingAppPages");
                    if (top.metric !== "switches" || top.report?.metric !== "switches" || cache.total !== 1 || !cache.row(0)) return;
                    if (cache.row(0).seconds !== 3 || daemon.metric !== "screen_time") throw new Error("Top apps switches are not independent");
                    const widgetGrid = root.locate(dashboard, item => item.objectName === "wellbeingDashboardGrid");
                    widgetGrid.resetWidgets();
                    root.stage = 103;
                } else if (root.stage === 103) {
                    const top = root.locate(dashboard, item => item.objectName === "wellbeingTopAppsWidget");
                    const cache = root.locate(top, item => item.objectName === "wellbeingAppPages");
                    if (top.metric !== "screen_time" || cache.total !== 160) return;
                    daemon.openWindow("app0"); root.stage = 1;
                } else if (root.stage === 1) {
                    root.view = root.findView();
                    if (!root.view || root.view.detailLoading || !root.view.detailReport) return;
                    root.assertToday();
                    if (!root.view.detailsOpen || root.view.detailReport.app_id !== "app0") throw new Error("App-specific opening failed");
                    const details = root.locate(root.view, item => item.objectName === "wellbeingAppDetails");
                    const overview = root.locate(root.view, item => item.objectName === "wellbeingOverview");
                    if (details.width !== overview.width || overview.visible) throw new Error("Insights details did not use the full page");
                    root.view.closeApp();
                    const usageSearch = root.locate(root.view, item => item.objectName === "wellbeingUsageSearch");
                    usageSearch.forceActiveFocus();
                    root.typeSearch(usageSearch, "e");
                    if (!usageSearch.getActiveFocus()) throw new Error("Insights search lost focus after one character");
                    root.typeSearch(usageSearch, "ditor test");
                    if (overview.model !== 2 || !overview.filtering) throw new Error("Today search did not replace the overview with matching apps");
                    usageSearch.text = "no-such-fixture-app";
                    if (overview.model !== 0) throw new Error("Today search kept rows from the previous term");
                    usageSearch.text = "editor test";
                    usageSearch.accepted();
                    if (!root.view.detailsOpen) throw new Error("Enter in search did not open a matching app");
                    root.view.closeApp();
                    usageSearch.text = "";
                    if (overview.filtering || overview.model !== 160) throw new Error("Clearing search did not restore the overview");
                    const periods = root.locate(root.navigation(), item => typeof item.selectItem === "function");
                    if (!periods || periods.width <= 0 || periods.width > root.navigation().width || periods.height <= 0) throw new Error("Period segments did not fill the toolbar");
                    periods.selectItem(1);
                    if (root.view.selection.kind !== "week") throw new Error("Period segment did not commit selection");
                    periods.selectItem(0);
                    periods.selectItem(5);
                    if (!root.navigation().editorOpen || root.view.selection.kind !== "day") throw new Error("Custom period did not preserve committed selection");
                    root.view.handleKeyEvent({key: Qt.Key_Escape});
                    const toolbarHeight = root.navigation().height;
                    root.navigation().openEditor("custom");
                    if (!root.view.calendarCreated) throw new Error("Calendar did not load on demand");
                    if (root.navigation().height !== toolbarHeight) throw new Error("Floating date picker resized the toolbar");
                    root.view.handleKeyEvent({key: Qt.Key_Escape});
                    if (root.view.calendarCreated || root.view.selection.kind !== "day")
                        throw new Error("Cancel did not discard the uncommitted date range");
                    root.navigation().openEditor("day");
                    if (!root.view.calendarCreated || root.navigation().height !== toolbarHeight)
                        throw new Error("Single-date picker did not float");
                    root.view.handleKeyEvent({key: Qt.Key_Escape});
                    root.view.select({kind: "month", anchor: root.today}); root.stage = 2;
                } else if (root.stage === 2) {
                    if (root.view.overviewLoading || !root.chart()) return;
                    daemon.independentWindow.minimized = true; root.stage = 3;
                } else if (root.stage === 3) {
                    if (root.view.live || root.chart()?.live) throw new Error("Minimized window retained active chart");
                    daemon.independentWindow.minimized = false; root.stage = 4;
                } else if (root.stage === 4) {
                    if (root.view.overviewLoading) return;
                    if (root.view.selection.kind !== "month") throw new Error("Restore changed the period");
                    daemon.openWindow(); root.assertToday();
                    root.cache().requestPage(1); root.cache().requestPage(2); root.cache().requestPage(3); root.stage = 5;
                } else if (root.stage === 5) {
                    if (daemon.busy || daemon.pending.length) return;
                    if (Object.keys(root.cache().pages).length > 3 || Object.values(root.cache().pages).reduce((sum, page) => sum + page.length, 0) > 150) throw new Error("Application page cache exceeded budget");
                    root.syncBeforeCatalog = daemon.lastSync; root.view.openManager(""); root.stage = 6;
                } else if (root.stage === 6) {
                    root.manager = root.locate(root.view, item => item.objectName === "wellbeingAppManager");
                    if (!root.manager?.catalog) return;
                    if (root.manager.catalog.total !== 160) throw new Error("Catalog paging lost apps");
                    if (!root.checkedPagination) {
                        const pages = root.locate(root.manager, item => item.objectName === "wellbeingPagination");
                        if (!pages?.visible || pages.pageCount !== 4 || pages.pages().join(",") !== "1,2,0,4") throw new Error("Page numbers did not appear");
                        pages.pageRequested(3); root.stage = 40; return;
                    }
                    if (daemon.lastSync !== root.syncBeforeCatalog) throw new Error("Catalog reply cleared sync timestamp");
                    root.apps = root.locate(root.view, item => item.objectName === "wellbeingAppsPage");
                    const catalogList = root.locate(root.manager, item => item.objectName === "wellbeingCatalogList");
                    const firstRow = catalogList.itemAtIndex(0);
                    const secondRow = catalogList.itemAtIndex(1);
                    if (!firstRow || !secondRow) return;
                    const startSelection = root.locate(root.manager, item => item.objectName === "wellbeingStartSelection");
                    const reviewSelection = root.locate(root.manager, item => item.objectName === "wellbeingReviewSelection");
                    const heading = root.locate(root.manager, item => item.objectName === "wellbeingCatalogHeading");
                    const savedCount = root.locate(heading, item => item.objectName === "wellbeingSavedAppCount");
                    const subtitle = root.locate(firstRow, item => item.objectName === "wellbeingCatalogRowSubtitle");
                    if (!heading?.visible || savedCount?.text !== "160 saved apps" || startSelection.text !== "Merge apps")
                        throw new Error("Apps heading is missing its saved count or merge action");
                    if (!subtitle || subtitle.visible || firstRow.topLeftRadius !== firstRow.bottomLeftRadius)
                        throw new Error("Apps rows leaked technical IDs or lost their independent card shape");
                    startSelection.clicked();
                    firstRow.clicked();
                    if (root.apps.inspecting || reviewSelection.enabled || !firstRow.isSelected) throw new Error("Selection mode did not select a single app");
                    secondRow.clicked();
                    if (!reviewSelection.enabled || !secondRow.isSelected) throw new Error("Two selected apps did not enable review");
                    if (!root.manager.handleEscape() || root.manager.selectingApps || root.manager.selectedIds.length) throw new Error("Escape did not cancel app selection");
                    const catalogSearchField = root.locate(root.manager,item=>item.objectName === "wellbeingCatalogSearch");
                    catalogSearchField.forceActiveFocus();
                    root.typeSearch(catalogSearchField, "a");
                    if (!catalogSearchField.getActiveFocus()) throw new Error("Apps search lost focus after one character");
                    root.typeSearch(catalogSearchField, "pp");
                    root.manager.selectedIds = ["app0"];
                    root.manager.appRequested("app1"); root.stage = 16;
                } else if (root.stage === 40) {
                    if (root.manager.loading || root.manager.catalog.offset !== 100) return;
                    root.manager.goToPage(1); root.stage = 41;
                } else if (root.stage === 41) {
                    if (root.manager.loading || root.manager.catalog.offset !== 0) return;
                    root.checkedPagination = true; root.stage = 6;
                } else if (root.stage === 7) {
                    if (!root.manager.preview) return;
                    if (!root.checkedSuggestionBack) {
                        root.checkedSuggestionBack = true;
                        root.manager.backFromPreview();
                        if (root.manager.mode !== "suggestions") throw new Error("Suggested preview Back left Suggestions");
                        root.stage = 34; return;
                    }
                    if (root.manager.preview.selected.current.total !== 20 || root.manager.preview.all_time.current.total !== 40) throw new Error("Combined preview is incorrect");
                    root.locate(root.manager, item => item.objectName === "wellbeingMergeName").text = "My tools";
                    const firstIcon = root.locate(root.manager, item => item.objectName === "wellbeingMergeIcon0");
                    const secondIcon = root.locate(root.manager, item => item.objectName === "wellbeingMergeIcon1");
                    if (!firstIcon?.isSelected || !secondIcon?.modelData.icon || firstIcon.modelData.icon === secondIcon.modelData.icon) throw new Error("Review did not show both archived icons");
                    secondIcon.clicked();
                    if (!secondIcon.isSelected || firstIcon.isSelected) throw new Error("Icon choice was not exclusive");
                    root.selectedMergeIcon = secondIcon.modelData.icon_hash;
                    root.view.navigate("archive"); root.view.navigate("apps"); root.stage=20;
                } else if (root.stage === 8) {
                    if (root.manager.pendingAction || root.manager.loading || !root.manager.catalog?.undo_available) return;
                    if (root.manager.catalog.total !== 159) throw new Error("Merge did not unify app rows");
                    if (root.manager.catalog.undo_preview?.group.icon_hash !== root.selectedMergeIcon) throw new Error("Merge did not save the selected icon");
                    if (!root.checkedSourceFilter) { root.apps.inspect("app0"); root.stage = 42; return; }
                    const groupsTab = root.locate(root.manager, item => item.objectName === "wellbeingMergedGroupsTab");
                    if (!groupsTab) throw new Error("Merged groups tab is missing");
                    groupsTab.clicked(); root.stage = 21;
                } else if (root.stage === 42) {
                    if (root.apps.loading || !root.apps.report) return;
                    const filter = root.locate(root.apps, item => item.objectName === "wellbeingDetailSourceFilter");
                    const filterButton = root.locate(root.apps, item => item.objectName === "wellbeingDetailFilterButton");
                    if (!filter?.visible || !filterButton?.visible || filterButton.variant !== "tonal" || root.apps.report.current.total !== 20) throw new Error("Group source filter missing");
                    if (filter.optionImages.length !== 3 || !filter.optionImages[1] || !filter.optionImages[2]) throw new Error("Source icons missing from filter");
                    const details = root.locate(root.apps, item => item.objectName === "wellbeingAppDetails");
                    if (details.sourceIcon({raw_id: "test-live", icon_url: ""}) !== "example-icon") throw new Error("Unarchived source did not use live desktop icon");
                    if (details.sourceIcon({raw_id: "test-missing", icon_url: ""}) !== "test-missing") throw new Error("Unresolved source did not use app ID fallback");
                    root.testedIcon = filter.optionImages[1];
                    filterButton.clicked();
                    if (!filter.menuOpen) throw new Error("Filter menu did not open");
                    filter.closeDropdownMenu();
                    root.stage = 44;
                } else if (root.stage === 44) {
                    const image = root.locate(iconRenderer, item => item !== iconRenderer && typeof item.imagePath === "string" && item.imagePath !== "");
                    if (!iconRenderer.isImage || !image) throw new Error("Filter icon does not use DMS image rendering");
                    if (image.status !== Image.Ready && ++root.iconChecks < 20) return;
                    if (image.status !== Image.Ready) throw new Error("Filter icon failed to load: " + image.imagePath + " status=" + image.status + " original=" + image._originalSource + " cached=" + image._fromCache);
                    root.locate(root.apps, item => item.objectName === "wellbeingDetailSourceFilter").valueChanged("app0"); root.stage = 43;
                } else if (root.stage === 43) {
                    if (root.apps.loading || root.apps.report?.source_id !== "app0") return;
                    if (root.apps.report.current.total !== 10 || root.locate(root.apps, item => item.objectName === "wellbeingDetailFilterButton").variant !== "filled") throw new Error("Source filter did not update statistics or active state");
                    root.apps.closeDetail(); root.checkedSourceFilter = true; root.stage = 8;
                } else if (root.stage === 21) {
                    if (root.manager.loading || !root.manager.groups) return;
                    if (root.manager.groups.total !== 1) throw new Error("Merged groups tab did not list the group");
                    root.manager.reviewGroup(root.manager.groups.groups[0]);
                    const editor = root.locate(root.manager, item => item.objectName === "wellbeingGroupEditor");
                    const memberIds = editor.group.members.map(app => app.id).sort().join(",");
                    if (!editor?.visible || memberIds !== "app0,app1") throw new Error("Group editor did not show its members");
                    if (!root.manager.handleEscape() || root.manager.mode !== "groups") throw new Error("Group editor cannot be cancelled");
                    root.manager.reviewGroup(root.manager.groups.groups[0]);
                    editor.removeRequested(editor.group.members[0]);
                    root.locate(root.manager, item => item.objectName === "wellbeingMergeConfirmation").options.onConfirm(); root.stage = 9;
                } else if (root.stage === 9) {
                    if (root.manager.pendingAction || root.manager.loading) return;
                    if (root.manager.groups.total !== 0) throw new Error("Undo did not remove the group");
                    root.view.navigate("insights");
                    root.view.select({kind: "custom", start: "1990-01-01", end: root.today}); root.stage = 10;
                } else if (root.stage === 10) {
                    if (root.view.overviewLoading || !root.chart()) return;
                    const surface = root.locate(root.view, item => item.objectName === "wellbeingChartSurface");
                    if (!surface || surface.width > root.view.width * 2 || root.chart().chartWidth <= root.view.width * 2) throw new Error("Long chart buffer was not bounded to viewport");
                    root.chart().focusPoint(0);
                    daemon.independentWindow.minimized = true; root.stage = 11;
                } else if (root.stage === 11) {
                    daemon.independentWindow.minimized = false;
                    daemon.independentWindow.contentItem.Window.window.width = 420;
                    SettingsData.reduceMotion = true;
                    daemon.openWindow(); root.stage = 12;
                } else if (root.stage === 12) {
                    if (root.view.overviewLoading) return;
                    if (root.view.width >= 820 || root.locate(root.view, item => item.objectName === "wellbeingPageMotion" && (item.animate || item.offset !== 0))) throw new Error("Narrow/reduced-motion state is incorrect");
                    root.assertToday();
                    root.view.openManager("");
                    root.apps = root.locate(root.view,item=>item.objectName === "wellbeingAppsPage");
                    root.locate(root.manager,item=>item.objectName === "wellbeingCatalogList").contentY = 120;
                    root.apps.inspect("app0"); root.stage = 17;
                } else if (root.stage === 13) {
                    root.archiveControls = root.locate(root.view, item => item.objectName === "wellbeingArchiveControls");
                    const period = root.locate(root.archiveControls, item => typeof item.initialSelection !== "undefined" && typeof item.refresh === "function");
                    if (!root.archiveControls || !period?.ready) return;
                    if (root.view.currentSection !== "archive") throw new Error("Archive did not stay in its destination");
                    for (const name of ["archiveLocalCard", "archiveBackupsCard", "archiveExportCard", "archiveStorageCard"]) {
                        const card = root.locate(root.archiveControls, item => item.objectName === name);
                        if (!card || card.height < 48 || card.width > root.archiveControls.width)
                            throw new Error("Archive card did not fit: " + name);
                    }
                    const location = root.locate(root.archiveControls, item => item.objectName === "archiveStorageLocation");
                    const path = root.locate(root.archiveControls, item => item.objectName === "archiveStoragePath");
                    if (!location || !path || path.visible) throw new Error("Archive location did not start collapsed");
                    location.activated();
                    if (!path.visible || !path.text.endsWith("archive.sqlite3")) throw new Error("Archive location did not reveal the path");
                    location.activated();
                    settingsWindow.active=true;
                    period.selection = {kind:"month",anchor:root.today}; period.refresh(); root.stage = 18;
                } else if (root.stage === 14) {
                    if (daemon.independentWindow || daemon.windowCreated) throw new Error("Closed full-window UI was retained");
                    dashboardCard.clicked(); root.stage = 15;
                } else if (root.stage === 16) {
                    if (!root.apps?.report || root.apps.loading) return;
                    if (root.apps.width < 820 || root.view.currentSection !== "apps" || root.apps.appId !== "app1" || root.manager.selectedIds[0] !== "app0" || root.manager.search !== "app") throw new Error("Inspection left Apps or lost selection");
                    const detailPage = root.locate(root.apps, item => item.objectName === "wellbeingAppDetails");
                    if (root.manager.visible || detailPage.width !== root.manager.width) throw new Error("Apps details did not use the full page");
                    root.apps.closeDetail();
                    root.view.navigate("archive"); root.view.navigate("apps");
                    if (root.locate(root.view,item=>item.objectName==="wellbeingAppManager") !== root.manager) throw new Error("Section switch recreated catalog");
                    root.manager.mode = "suggestions"; root.manager.offset = 0;
                    root.manager.refreshSuggestions(); root.stage = 33;
                } else if (root.stage === 33) {
                    if (root.manager.loading || !root.manager.matches) return;
                    const list = root.locate(root.manager, item => item.objectName === "wellbeingCatalogList");
                    if (list.count !== 1) throw new Error("Expected one metadata-backed suggestion");
                    const row = list.itemAtIndex(0);
                    if (!row) return;
                    row.clicked(); root.stage = 7;
                } else if (root.stage === 34) {
                    if (root.manager.loading) return;
                    const list = root.locate(root.manager, item => item.objectName === "wellbeingCatalogList");
                    const review = root.locate(list.itemAtIndex(0), item => item.objectName === "wellbeingReviewSuggestion");
                    if (!review) return;
                    review.clicked(); root.stage = 7;
                } else if (root.stage === 20) {
                    if (root.manager.loading || !root.manager.preview) return;
                    if (root.locate(root.manager, item => item.objectName === "wellbeingMergeName").text !== "My tools" || root.manager.iconIndex !== 1) throw new Error("Returning to preview lost the edited name or icon");
                    const combine = root.locate(root.manager, item => item.objectName === "wellbeingConfirmMerge");
                    if (!combine?.enabled) throw new Error("Suggested merge confirmation stayed disabled");
                    combine.clicked();
                    const confirmation = root.locate(root.manager, item => item.objectName === "wellbeingMergeConfirmation");
                    if (!confirmation?.options?.onConfirm) throw new Error("Merge confirmation did not open");
                    confirmation.options.onConfirm(); root.stage=8;
                } else if (root.stage === 17) {
                    if (root.apps.loading || !root.apps.report) return;
                    if (root.locate(root.manager,item=>item.objectName === "wellbeingCatalogList").count === 0 || Math.abs(root.locate(root.manager,item=>item.objectName === "wellbeingCatalogList").contentY - 120) > 1) throw new Error("Hidden catalog lost its model or scroll position");
                    if (root.apps.width >= 820 || root.view.currentSection !== "apps") throw new Error("Narrow app inspection left Apps");
                    const inlineBack = root.locate(root.apps, item => item.objectName === "digitalActivityBack" && item.visible);
                    const windowContent = daemon.independentWindow.contentItem;
                    const back = root.view.externalBack
                        ? root.locate(windowContent, item => item.objectName === "digitalActivityBack" && item.visible)
                        : inlineBack;
                    const calendar = root.locate(root.apps, item => typeof item.openEditor === "function" && item.visible);
                    if (!back || !calendar || back.mapToItem(root.apps, 0, 0).y >= calendar.mapToItem(root.apps, 0, 0).y)
                        throw new Error("Shared Back is not above the period selector");
                    if (root.view.externalBack && (inlineBack || back.parent.title !== "Digital Activity"))
                        throw new Error("Standalone Back is not in the title bar");
                    back.clicked();
                    if (root.apps.inspecting) throw new Error("Back did not return to catalog");
                    root.stage = 47;
                } else if (root.stage === 47) {
                    if (root.manager.loading) return;
                    const catalogList = root.locate(root.manager, item => item.objectName === "wellbeingCatalogList");
                    if (Math.abs(catalogList.contentY - 120) > 1) throw new Error("Back did not restore the Apps catalog position");
                    root.view.openArchive(); root.stage=13;
                } else if (root.stage === 18) {
                    const period = root.locate(root.archiveControls, item => typeof item.initialSelection !== "undefined" && typeof item.refresh === "function");
                    const settingsPeriod=root.locate(settingsWindow.item?.contentItem,item=>typeof item.initialSelection !== "undefined" && typeof item.refresh === "function");
                    if (!period.ready || !settingsPeriod?.ready) return;
                    if (period.report.period !== "month" || settingsPeriod.report.period !== "day") throw new Error("Archive/settings export requests interfered");
                    settingsWindow.active=false;
                    if (root.view.selection.kind !== "day") throw new Error("Export period changed Insights");
                    const picker = root.locate(root.archiveControls,item=>typeof item.suggestedName === "string");
                    root.locate(root.archiveControls, item => item.objectName === "archiveSaveBackup").activated();
                    const modal = root.locate(picker,item=>typeof item.defaultName === "string");
                    if (!modal?.opened || modal.mode !== "save") throw new Error("Save picker did not open");
                    modal.accepted([Quickshell.env("XDG_STATE_HOME")+"/test-backup.json"]); root.stage=19;
                } else if (root.stage === 19) {
                    if (root.archiveControls.actionPending) return;
                    if (root.archiveControls.feedbackError || !root.archiveControls.feedback.includes("Saved:")) throw new Error("Backup action did not report success locally");
                    root.archiveControls.execute("backup","relative.json");
                    if (!root.archiveControls.feedbackError) throw new Error("Invalid typed path accepted");
                    const picker = root.locate(root.archiveControls,item=>typeof item.suggestedName === "string");
                    root.locate(root.archiveControls, item => item.objectName === "archiveRestoreBackup").activated();
                    const modal = root.locate(picker, item => typeof item.defaultName === "string");
                    if (!modal?.opened || modal.mode !== "open") throw new Error("Restore picker did not open");
                    if (!root.archiveControls.handleEscape()) throw new Error("Picker Escape was not handled");
                    root.stage = 61;
                } else if (root.stage === 61) {
                    const picker = root.locate(root.archiveControls, item => typeof item.suggestedName === "string");
                    if (picker.opened) return;
                    const exportButton = root.locate(root.archiveControls, item => item.objectName === "archiveExportCsv");
                    if (!exportButton?.enabled) return;
                    exportButton.clicked();
                    const modal = root.locate(picker, item => typeof item.defaultName === "string");
                    if (!modal?.opened || modal.mode !== "save" || picker.operation !== "export") throw new Error("CSV picker did not open");
                    modal.accepted([Quickshell.env("XDG_STATE_HOME") + "/test-usage.csv"]);
                    root.stage = 62;
                } else if (root.stage === 62) {
                    if (root.archiveControls.actionPending) return;
                    if (root.archiveControls.feedbackError || !root.archiveControls.feedback.includes("test-usage.csv"))
                        throw new Error("CSV export did not report success");
                    root.locate(root.archiveControls, item => item.objectName === "archiveDelete").activated();
                    const confirmation = root.locate(root.archiveControls, item => item.objectName === "archiveConfirmation");
                    if (!confirmation?.options?.danger || !confirmation.options.title.includes("Delete") || root.archiveControls.actionPending)
                        throw new Error("Delete did not show a confirmation before the action");
                    confirmation.options = null;
                    daemon.closeWindow(); root.stage=14;
                } else if (root.stage === 15) {
                    root.view = root.findView(); if (!root.view?.report) return;
                    root.assertToday();
                    const overview = root.locate(root.view, item => item.objectName === "wellbeingOverview");
                    overview.contentY = 120; overview.savedY = 120;
                    root.view.openApp("app0"); root.stage = 30;
                } else if (root.stage === 30) {
                    if (root.view.detailLoading || !root.view.detailReport) return;
                    root.continuityPanel = root.locate(root.view, item => item.objectName === "wellbeingAppDetails");
                    const scroll = root.locate(root.continuityPanel, item => item.objectName === "wellbeingDetailScroll");
                    scroll.contentY = Math.min(24, Math.max(0, scroll.contentHeight - scroll.height)); root.retainedDetailY = scroll.contentY;
                    root.view.closeApp(); root.view.navigate("archive"); root.view.navigate("insights"); root.stage = 31;
                } else if (root.stage === 31) {
                    if (root.view.overviewLoading) return;
                    const overview = root.locate(root.view, item => item.objectName === "wellbeingOverview");
                    if (Math.abs(overview.contentY - 120) > 1) throw new Error("Back/section switch reset Insights scroll");
                    root.view.openApp("app0"); root.stage = 32;
                } else if (root.stage === 32) {
                    if (root.view.detailLoading) return;
                    const panel = root.locate(root.view, item => item.objectName === "wellbeingAppDetails");
                    const scroll = root.locate(panel, item => item.objectName === "wellbeingDetailScroll");
                    if (panel !== root.continuityPanel || Math.abs(scroll.contentY - root.retainedDetailY) > 1) throw new Error("Reopening the same app lost detail state");
                    root.view.closeApp();
                    const picker = root.locate(root.view, item => item.objectName === "digitalActivityMetric");
                    if (!picker || picker.optionValues.join(",") !== "screen_time,openings,switches") throw new Error("Native metric picker missing its choices");
                    picker.selectedIndex = 1;
                    picker.selectCurrent();
                    root.stage = 35;
                } else if (root.stage === 35) {
                    if (root.view.overviewLoading || dashboard.report?.metric !== "openings") return;
                    if (root.view.report?.metric !== "openings" || root.view.report.current.total !== 3 || service.savedMetric !== "openings" || dashboard.report.current.total !== 3 || dashboardCard.report?.metric !== "screen_time")
                        throw new Error("Openings did not reach the overview/dashboard or persist");
                    const picker = root.locate(root.view, item => item.objectName === "digitalActivityMetric");
                    picker.selectedIndex = 2;
                    picker.selectCurrent();
                    root.view.openApp("app0");
                    root.stage = 36;
                } else if (root.stage === 36) {
                    if (root.view.detailLoading || root.view.overviewLoading) return;
                    if (root.view.detailReport?.metric !== "switches" || root.view.detailReport.current.total !== 3 || service.savedMetric !== "switches")
                        throw new Error("App details did not follow the selected metric");
                    const openings = root.locate(dashboard, item => item.objectName === "wellbeingMetricWidget_openings");
                    if (openings?.report?.metric !== "openings" || openings.report.current.total !== 3 || dashboardCard.report?.metric !== "screen_time")
                        throw new Error("Fixed dashboard totals changed with the Insights metric");
                    root.view.closeApp();
                    const yesterday = new Date();
                    yesterday.setDate(yesterday.getDate() - 1);
                    root.view.select({kind: "day", anchor: Qt.formatDateTime(yesterday, "yyyy-MM-dd")});
                    root.stage = 37;
                } else if (root.stage === 37) {
                    if (root.view.overviewLoading) return;
                    if (root.view.report?.metric !== "switches" || root.view.report.current.observed_days !== 0)
                        throw new Error("Legacy history gained event coverage");
                    daemon.closeWindow();
                    root.stage = 38;
                } else if (root.stage === 38) {
                    if (daemon.independentWindow || daemon.windowCreated) return;
                    daemon.openWindow();
                    root.stage = 39;
                } else if (root.stage === 39) {
                    root.view = root.findView();
                    if (!root.view?.report || root.view.overviewLoading) return;
                    const picker = root.locate(root.view, item => item.objectName === "digitalActivityMetric");
                    if (picker.currentValue !== "switches" || root.view.report.current.start !== root.today)
                        throw new Error("Reopening did not keep the selected metric and reset the period");
                    const primary = root.locate(root.view, item => item.objectName === "digitalActivityPrimaryNavigation");
                    const devicesTab = root.locate(primary, item => item.objectName === "digitalActivityDevicesTab");
                    const settingsGear = root.locate(root.view, item => item.objectName === "digitalActivitySettingsGear");
                    if (!devicesTab || !settingsGear || Math.abs(primary.x + primary.width / 2 - primary.parent.width / 2) > 1
                        || primary.x + primary.width > settingsGear.x)
                        throw new Error("Primary tabs are not centered or overlap Settings");
                    if (primary.height > 44 || primary.width >= 400 || devicesTab.text !== "Devices")
                        throw new Error("Primary tabs are not compact, or hid their labels at desktop width: " + primary.width + "x" + primary.height);
                    devicesTab.clicked();
                    root.stage = 140;
                } else if (root.stage === 140) {
                    const keyboard = root.locate(root.view, item => item.objectName === "digitalActivityKeyboard");
                    if (!keyboard?.report) return;
                    if (root.view.currentArea !== "devices" || keyboard.report.current.total !== 6
                            || keyboard.report.current.counts["113"] !== 2 || !root.locate(keyboard, item => item.objectName === "digitalActivityHeatmap"))
                        throw new Error("Keyboard metrics and heatmap did not reach the Devices destination");
                    const average = root.locate(keyboard, item => item.objectName === "digitalActivityKeyboardAverage");
                    const trend = root.locate(keyboard, item => item.objectName === "digitalActivityKeyboardTrend");
                    const heatmap = root.locate(keyboard, item => item.objectName === "digitalActivityHeatmap");
                    const extras = root.locate(heatmap, item => item.objectName === "digitalActivityKeyboardExtras");
                    const ranking = root.locate(heatmap, item => item.objectName === "digitalActivityKeyboardRankings");
                    if ((average?.visible ?? false) || !trend.hourly || trend.points.length !== 24 || trend.points[0].value !== null
                        || heatmap.topKeys.length !== 2 || heatmap.extrasExpanded)
                        throw new Error("Day keyboard dashboard is not showing the hourly, single-metric view");
                    extras.clicked();
                    if (!heatmap.extrasExpanded || !root.locate(heatmap, item => item.iconName === "volume_off"))
                        throw new Error("Media keys did not expand with icons");
                    extras.clicked();
                    const firstKey = root.locate(heatmap, item => item.code === 30);
                    firstKey.activated();
                    if (heatmap.selectedCode !== 30 || !firstKey.selected) throw new Error("Heatmap key selection is not linked to the rankings");
                    if (!ranking.visible || ranking.columns < 1) throw new Error("Key rankings did not appear");
                    keyboard.selection = {kind: "month", anchor: root.today};
                    keyboard.refresh();
                    root.stage = 139;
                } else if (root.stage === 139) {
                    const keyboard = root.locate(root.view, item => item.objectName === "digitalActivityKeyboard");
                    const average = root.locate(keyboard, item => item.objectName === "digitalActivityKeyboardAverage");
                    const trend = root.locate(keyboard, item => item.objectName === "digitalActivityKeyboardTrend");
                    if (!keyboard.report?.timeline?.[0]?.label || keyboard.report.timeline[0].label.length !== 10) return;
                    if (!(average?.visible ?? false) || trend.hourly || keyboard.report.current.average !== 6)
                        throw new Error("Month keyboard dashboard did not show the average and daily buckets");
                    keyboard.selection = {kind: "day", anchor: root.today};
                    root.locate(keyboard, item => item.objectName === "keyboardMetricSelector").valueChanged("repeats");
                    root.stage = 141;
                } else if (root.stage === 141) {
                    const keyboard = root.locate(root.view, item => item.objectName === "digitalActivityKeyboard");
                    if (keyboard.report?.keyboard_metric !== "repeats") return;
                    if (keyboard.report.current.total !== 11 || keyboard.report.current.counts["30"] !== 11)
                        throw new Error("Repeat metrics did not replace the press report");
                    const keyboardDevice = keyboard.catalog.find(device => device.name.startsWith("Fixture keyboard"));
                    keyboard.deviceId = keyboardDevice.id;
                    keyboard.refresh();
                    root.view.switchArea("settings");
                    if (root.view.currentSection !== "archive" || keyboard.live || keyboard.token !== "")
                        throw new Error("Settings did not route to Archive or Keyboard kept reporting in the background");
                    root.view.navigate("tracking");
                    root.view.switchArea("devices");
                    if (keyboard.deviceId !== keyboardDevice.id) throw new Error("Device selection did not survive navigation");
                    root.view.switchArea("settings");
                    if (root.view.currentSection !== "tracking") throw new Error("Settings selection was lost");
                    const tracking = root.locate(root.view, item => item.objectName === "digitalActivityTrackingPage");
                    for (const id of ["trackingDeviceCard", "trackingPerformanceCard", "trackingWellbeingCard"]) {
                        const card = root.locate(tracking, item => item.objectName === id);
                        if (!card || card.width > tracking.width || card.height < 50)
                            throw new Error("Settings card did not fit: " + id);
                    }
                    tracking.controller = trackingFixture;
                    const toggle = root.locate(tracking, item => item.objectName === "deviceTrackingToggle");
                    if (!toggle?.checked) throw new Error("Tracking toggle did not reflect the collector preference");
                    toggle.handleClick();
                    const status = root.locate(tracking, item => item.objectName === "keyboardConnectionStatus");
                    if (trackingFixture.keyboardTracking || toggle.checked || status.text !== "Tracking paused")
                        throw new Error("Tracking toggle did not pause device collection");
                    toggle.handleClick();
                    if (!trackingFixture.keyboardTracking || !toggle.checked) throw new Error("Tracking toggle did not resume device collection");
                    const field = root.locate(tracking, item => item.objectName === "keyboardRefreshInterval");
                    const save = root.locate(tracking, item => item.objectName === "trackingSaveInterval");
                    const error = root.locate(tracking, item => item.objectName === "trackingIntervalError");
                    const original = trackingFixture.keyboardInterval;
                    if (save.visible) throw new Error("Save should not show for the stored interval");
                    field.text = "3601";
                    if (!save.visible || save.enabled || !error.visible) throw new Error("Invalid interval was not rejected");
                    const updated = original === 3 ? 4 : 3;
                    field.text = String(updated);
                    if (!save.visible || !save.enabled || error.visible) throw new Error("Valid changed interval could not be saved");
                    save.clicked();
                    if (trackingFixture.keyboardInterval !== updated || save.visible) throw new Error("Save did not update the interval and disappear");
                    tracking.controller = daemon;
                    root.locate(tracking, item => item.objectName === "trackingWellbeingLink").activated();
                    if (PopoutService.lastSettingsTab !== "wellbeing") throw new Error("Wellbeing row did not request the correct DMS page");

                    root.view.switchArea("wellbeing");
                    if (root.view.currentSection !== "insights") throw new Error("Wellbeing route was lost");
                    root.view.switchArea("devices");
                    root.view.navigate("manageDevices");
                    root.stage = 142;
                } else if (root.stage >= 142) {
                    DeviceChecks.step(root);
                }
            } catch (error) { console.error("STARTUP_UI_FAIL", root.stage, String(error), error.stack); Qt.exit(1); }
        }
    }
    Timer { interval: 32000; running: true; onTriggered: { console.error("STARTUP_UI_TIMEOUT", root.stage, daemon.errorMessage, daemon.todaySnapshot?.apps_total, root.locate(dashboard, item => item.objectName === "wellbeingTodayApps")?.count); Qt.exit(1); } }
}
