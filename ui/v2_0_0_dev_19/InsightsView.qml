// Window shell with top-level tabs, contextual sidebar, and persistent destinations.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Modules.DDash
import "Presentation.js" as Dates
import "ViewState.js" as ViewState

DashTabComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    property bool standalone: false
    property bool externalBack: false
    signal externalBackFocusRequested()
    readonly property string backDestination: {
        if (currentArea === "network") return networkPage.item?.backDestination ?? "";
        if (currentArea === "ai") return aiPage.item?.backDestination ?? "";
        if (currentSection === "insights" && detailsOpen) return I18n.trFor(pluginId, "Back to Insights");
        if (currentSection === "apps") return appsPage.page?.backDestination ?? "";
        if (currentSection === "manageDevices") return deviceManager.page?.backDestination ?? "";
        if (currentSection === activitySection) return I18n.trFor(pluginId, "Back to device");
        return "";
    }
    function goBack() {
        if (currentArea === "network") networkPage.item?.handleEscape();
        else if (currentArea === "ai") aiPage.item?.handleEscape();
        else if (currentSection === "insights" && detailsOpen) { navigation.cancelEditor(); closeApp(); }
        else if (currentSection === "apps") appsPage.page?.goBack();
        else if (currentSection === "manageDevices") deviceManager.page?.handleEscape();
        else if (currentSection === activitySection) returnToDeviceDetails();
    }
    readonly property string queryKey: standalone ? "window" : "selection"
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property var report: null
    property var detailReport: null
    property bool overviewLoading: false
    property bool detailLoading: false
    property string overviewToken: ""
    property string detailToken: ""
    property int requestCounter: 0
    property string activeAppId: ""
    property string detailSourceId: ""
    property bool detailsOpen: false
    property bool completed: false
    property bool sessionStarted: false
    property bool openingPrepared: false
    property bool resetting: false
    property int sectionDirection: 1
    property string currentSection: "insights"
    readonly property string currentArea: ["manageDevices", "keyboard", "pointing", "screens"].includes(currentSection) ? "devices"
        : currentSection.startsWith("network") ? "network"
        : currentSection.startsWith("ai") ? "ai"
        : ["archive", "tracking"].includes(currentSection) ? "settings" : "wellbeing"
    property string wellbeingSection: "insights"
    property string devicesSection: "keyboard"
    property bool deviceManagerVisited: false
    property bool pointingVisited: false
    property bool screensVisited: false
    property string networkSection: "networkOverview"
    property bool networkVisited: false
    property string aiSection: "aiOverview"
    property bool aiVisited: false
    property string settingsSection: "archive"
    property bool keyboardVisited: false
    property bool appsVisited: false
    property bool archiveVisited: false
    readonly property bool sidebar: width >= Theme.fontSizeMedium * 64
    property string managementAppId: ""
    readonly property bool dashboardEntry: !standalone && live && (!dashHost || (dashHost.dashVisible && dashHost.activeTabId === entryId))
    readonly property alias calendarCreated: navigation.calendarCreated
    readonly property bool detailsCreated: details.item !== null
    readonly property int archiveFirstDay: controller?.firstDayOfWeek ?? 1
    readonly property string archiveDate: controller?.currentDate ?? ""
    readonly property string archiveError: controller?.errorMessage ?? ""
    focusTarget: navigation.focusTarget
    implicitHeight: DashMetrics.tabMinHeight
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true
    readonly property string metric: controller?.metric ?? "screen_time"
    onMetricChanged: refresh()
    menuActions: [{label: I18n.trFor(pluginId, "Digital Wellbeing settings"), iconName: "settings", action: () => root.openSettings()}]
    onControllerChanged: if (sessionStarted) refresh(true)
    onDashboardEntryChanged: if (completed && dashboardEntry) beginOpening()
    onLiveChanged: {
        if (!completed) return;
        if (live && standalone) {
            if (openingPrepared) openingPrepared = false;
            else refresh();
        }
        else navigation.cancelEditor();
    }
    onArchiveFirstDayChanged: refresh()
    // Date updates may originate inside requestQuery; defer to avoid replacing its subscriber token reentrantly.
    onArchiveDateChanged: Qt.callLater(() => root.refresh())
    onArchiveErrorChanged: if (archiveError) { overviewLoading = false; detailLoading = false; }
    Component.onCompleted: { completed = true; if (dashboardEntry) beginOpening(); }
    Connections {
        target: root.controller
        function onArchiveChanged() { root.refresh(); }
        function onActivityChanged() { if (root.metric !== "screen_time") root.refresh(); }
        function onResultsChanged() { root.acceptResults(); }
    }

    function token() { return queryKey + ":" + Date.now() + ":" + (++requestCounter); }
    function beginOpening() {
        resetting = true;
        sessionStarted = true;
        openingPrepared = standalone && !live;
        overviewToken = ""; detailToken = "";
        overviewLoading = false; detailLoading = false;
        navigation.resetEditor();
        activitySection = "";
        currentSection = "insights";
        wellbeingSection = "insights";
        settingsSection = "archive";
        devicesSection = "keyboard";
        networkSection = "networkOverview";
        networkVisited = false;
        aiSection = "aiOverview";
        aiVisited = false;
        appsPage.page?.resetForOpening();
        detailsOpen = false;
        clearApp();
        report = null;
        selection = {kind: "day", anchor: Dates.dateKey(new Date())};
        archivePage.page?.resetForOpening();
        overview.resetForOpening();
        refresh(true);
        resetting = false;
    }
    function select(next) {
        if (!Dates.validSelection(next, Dates.dateKey(new Date()))) return;
        selection = next;
        refresh();
    }
    function refresh(force) {
        if ((!live && force !== true) || currentSection !== "insights" || !controller || !sessionStarted) return;
        overviewToken = token();
        overviewLoading = true;
        controller.requestQuery(Object.assign({}, selection, {request_token: overviewToken, metric: metric}), queryKey);
        if (detailsOpen) refreshDetail();
    }
    function refreshDetail() {
        if (!live || currentSection !== "insights" || !controller || !activeAppId || !detailsOpen) return;
        detailToken = token();
        detailLoading = true;
        controller.requestAppQuery(activeAppId, Object.assign({}, selection, {request_token: detailToken, source_id: detailSourceId, metric: metric}), queryKey + "App");
    }
    function acceptResults() {
        const overview = controller?.results[queryKey];
        if (ViewState.matches(overview, overviewToken)) { report = overview; overviewLoading = false; }
        const details = controller?.results[queryKey + "App"];
        if (detailsOpen && ViewState.matches(details, detailToken, activeAppId)) { detailReport = details; detailLoading = false; }
    }
    function openApp(appId) {
        if (!appId) return;
        if (appId !== activeAppId) { detailReport = null; detailSourceId = ""; }
        activeAppId = appId;
        detailsOpen = true;
        refreshDetail();
        Qt.callLater(() => {
            if (!root.detailsOpen || !root.live) return;
            if (root.externalBack) root.externalBackFocusRequested();
            else insightsBack.forceActiveFocus();
        });
    }
    function clearApp() { activeAppId = ""; detailSourceId = ""; detailReport = null; }
    function closeApp() {
        detailsOpen = false;
        detailToken = "";
        detailLoading = false;
        if (overview.currentItem) overview.currentItem.forceActiveFocus();
        else overview.forceActiveFocus();
    }
    function openSettings() {
        if (!standalone) PopoutService.closeDankDash();
        PopoutService.openSettingsWithTab("wellbeing");
    }
    function switchArea(area) {
        if (currentArea === area) return;
        navigate(area === "wellbeing" ? wellbeingSection : area === "devices" ? devicesSection : area === "network" ? networkSection
            : area === "ai" ? aiSection : settingsSection);
    }
    function navigate(section) {
        const sections = ["insights", "apps", "manageDevices", "keyboard", "pointing", "screens", "networkOverview", "networkInterfaces", "networkConnections", "networkHistory", "aiOverview", "aiAgents", "aiModels", "aiAccounts", "archive", "tracking"];
        if (section === currentSection || !sections.includes(section)) return;
        sectionDirection = sections.indexOf(section) > sections.indexOf(currentSection) ? 1 : -1;
        navigation.cancelEditor();
        activitySection = "";
        currentSection = section;
        if (currentArea === "wellbeing") wellbeingSection = section;
        if (currentArea === "settings") settingsSection = section;
        if (currentArea === "devices") devicesSection = section;
        if (currentArea === "network") { networkSection = section; networkVisited = true; }
        if (currentArea === "ai") { aiSection = section; aiVisited = true; }
        if (section === "manageDevices") deviceManagerVisited = true;
        if (section === "pointing") pointingVisited = true;
        if (section === "screens") screensVisited = true;
        if (section === "keyboard") keyboardVisited = true;
        if (section === "apps") appsVisited = true;
        if (section === "archive") archiveVisited = true;
        if (section === "insights") refresh();
    }
    function openManager(appId) {
        managementAppId = appId || "";
        const visited = appsVisited;
        navigate("apps");
        if (appId && visited) appsPage.page?.selectForMerge(appId);
    }
    property string activitySection: ""
    property string keyboardActivityId: ""
    property string pointingActivityId: ""
    property string screenActivityId: ""
    function openDeviceActivity(device) {
        if (!device?.id) return;
        const section = device.kind === "keyboard" ? "keyboard" : device.kind === "screen" ? "screens" : "pointing";
        if (section === "keyboard") {
            keyboardActivityId = "device:" + device.id;
            if (keyboardPage.page) keyboardPage.page.deviceId = keyboardActivityId;
        } else if (section === "screens") {
            screenActivityId = device.id;
            if (screensPage.page) screensPage.page.deviceId = screenActivityId;
        } else {
            pointingActivityId = device.id;
            if (pointingPage.page) pointingPage.page.deviceId = pointingActivityId;
        }
        navigate(section);
        activitySection = section;
        if (externalBack) Qt.callLater(() => root.externalBackFocusRequested());
    }
    function returnToDeviceDetails() {
        navigate("manageDevices");
        if (externalBack) Qt.callLater(() => root.externalBackFocusRequested());
        return true;
    }
    function openArchive() { navigate("archive"); }
    function handleKeyEvent(event) {
        if (event.key !== Qt.Key_Escape) return false;
        if (navigation.editorOpen) { navigation.cancelEditor(); return true; }
        if (currentSection === "manageDevices") return deviceManager.page?.handleEscape() ?? false;
        if (currentSection === "keyboard" && keyboardPage.page?.handleEscape()) return true;
        if (currentSection === "pointing" && pointingPage.page?.handleEscape()) return true;
        if (currentSection === "screens" && screensPage.page?.handleEscape()) return true;
        if (currentSection === activitySection) return returnToDeviceDetails();
        if (currentArea === "network") return networkPage.item?.handleEscape() ?? false;
        if (currentArea === "ai") return aiPage.item?.handleEscape() ?? false;
        if (currentSection === "tracking") return false;
        if (currentSection === "apps") return appsPage.page?.handleEscape() ?? false;
        if (currentSection === "archive") return archivePage.page?.handleEscape() ?? false;
        if (detailsOpen) { closeApp(); return true; }
        if (overview.searchField?.getActiveFocus() && overview.searchText !== "") { overview.searchField.clear(); return true; }
        return false;
    }
    Keys.onEscapePressed: event => event.accepted = root.handleKeyEvent(event)
    Shortcut {
        sequences: [StandardKey.Find]
        enabled: root.live && (root.currentSection === "insights" && !root.detailsOpen
            || root.currentSection === "apps" && !appsPage.page?.inspecting)
        onActivated: {
            if (root.currentSection === "apps") appsPage.page?.focusSearch();
            else overview.focusSearch();
        }
    }

    ActivityNavigation {
        id: primary
        width: parent.width
        area: root.currentArea
        onAreaRequested: area => root.switchArea(area)
    }
    SectionNavigation {
        id: destinations
        section: root.currentSection
        area: root.currentArea
        anchors.top: primary.bottom
        anchors.topMargin: Theme.spacingS
        anchors.left: parent.left
        width: root.sidebar ? 144 : Math.max(68, Theme.fontSizeMedium * 5)
        height: implicitHeight
        onSectionRequested: section => root.navigate(section)
    }
    ActivityBackButton {
        id: activityBack
        anchors.left: body.left
        anchors.top: destinations.top
        visible: !root.externalBack && root.currentSection === root.activitySection
        destinationLabel: root.backDestination
        onClicked: root.returnToDeviceDetails()
    }
    Item {
        id: body
        anchors.left: destinations.right
        anchors.leftMargin: root.sidebar ? Theme.spacingL : Theme.spacingS
        anchors.right: parent.right
        anchors.top: activityBack.visible ? activityBack.bottom : destinations.top
        anchors.topMargin: activityBack.visible ? Theme.spacingS : 0
        anchors.bottom: parent.bottom
        Item {
            anchors.fill: parent
            visible: root.currentSection === "insights"
            transform: Translate { x: insightsMotion.offset }
            PageMotion { id: insightsMotion; target: parent; shown: root.live && root.currentSection === "insights"; direction: root.sectionDirection }
            Column {
                id: toolbar
                width: parent.width
                spacing: Theme.spacingS
                ActivityBackButton {
                    id: insightsBack
                    visible: root.detailsOpen && !root.externalBack
                    destinationLabel: I18n.trFor(root.pluginId, "Back to Insights")
                    onClicked: root.closeApp()
                }
                Item {
                    visible: !root.detailsOpen
                    width: parent.width
                    height: Math.max(insightsTitle.implicitHeight, metricHost.visible ? metricHost.height : 0)
                    StyledText {
                        id: insightsTitle
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - metricHost.width - Theme.spacingS)
                        text: I18n.trFor(root.pluginId, "Insights")
                        font.pixelSize: Theme.fontSizeLarge
                        font.weight: Theme.fontWeightMedium
                        elide: Text.ElideRight
                    }
                    Item {
                        id: metricHost
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.currentSection === "insights" && !root.detailsOpen
                        width: visible ? metricTrigger.width : 0
                        height: metricTrigger.implicitHeight
                        DButton {
                            id: metricTrigger
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, metricHost.parent.width * 0.58)
                            text: I18n.trFor(root.pluginId, Dates.metricLabel(root.metric))
                            iconName: "expand_more"
                            variant: "tonal"
                            buttonHeight: Theme.buttonHeightXS
                            Accessible.name: I18n.trFor(root.pluginId, "Activity metric") + ": " + text
                            onClicked: metricPicker.openDropdownMenu()
                        }
                        DDropdown {
                            id: metricPicker
                            objectName: "digitalActivityMetric"
                            showTrigger: false
                            popupAnchorItem: metricTrigger
                            focusReturnTarget: metricTrigger
                            alignPopupRight: true
                            dropdownWidth: Math.max(176, metricTrigger.width)
                            optionValues: ["screen_time", "openings", "switches"]
                            options: optionValues.map(value => I18n.trFor(root.pluginId, Dates.metricLabel(value)))
                            currentValue: root.metric
                            onValueChanged: value => root.controller?.selectMetric(value)
                        }
                    }
                }
                PeriodNavigation {
                    id: navigation
                    width: parent.width
                    pluginId: root.pluginId
                    selection: root.selection
                    report: root.report
                    today: root.archiveDate || Dates.dateKey(new Date())
                    firstDay: root.archiveFirstDay
                    immediate: root.resetting
                    maximumCalendarHeight: Math.max(240, Math.min(480, root.height - 150))
                    live: root.live && root.currentSection === "insights"
                    onSelectionRequested: next => root.select(next)
                }
                StyledText { width: parent.width; visible: root.archiveError !== ""; text: root.archiveError; color: Theme.error; wrapMode: Text.WordWrap }
            }
            Item {
                id: workspace
                anchors.top: toolbar.bottom
                anchors.topMargin: Theme.spacingM
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                OverviewPane {
                    id: overview
                    width: workspace.width
                    height: workspace.height
                    report: (root.report?.metric ?? "screen_time") === root.metric ? root.report : null
                    metric: root.metric
                    selectionKind: root.selection.kind
                    selection: root.selection
                    controller: root.controller
                    immediate: root.resetting
                    loading: root.overviewLoading
                    live: root.live && root.currentSection === "insights" && !root.detailsOpen
                    enabled: !root.detailsOpen
                    visible: !root.detailsOpen
                    onAppRequested: appId => root.openApp(appId)
                    transform: Translate { x: overviewMotion.offset }
                    PageMotion { id: overviewMotion; target: overview; shown: root.live && root.currentSection === "insights" && !root.detailsOpen; direction: -1 }
                    onPeriodRequested: next => root.select(next)
                }
                Loader {
                    id: details
                    readonly property AppDetails panel: item as AppDetails
                    active: root.activeAppId !== ""
                    opacity: 1
                    enabled: root.detailsOpen
                    transform: Translate { x: detailMotion.offset }
                    PageMotion { id: detailMotion; target: details; shown: root.live && root.detailsOpen && root.currentSection === "insights" }
                    width: workspace.width
                    height: parent.height
                    visible: root.detailsOpen
                    sourceComponent: AppDetails {
                        appId: root.activeAppId
                        report: root.detailReport
                        sourceId: root.detailSourceId
                        onSourceRequested: sourceId => { root.detailSourceId = sourceId; root.refreshDetail(); }
                        loading: root.detailLoading
                        live: root.live && root.detailsOpen && root.currentSection === "insights"
                        onPeriodRequested: next => root.select(next)
                        onMergeRequested: appId => root.openManager(appId)
                    }
                }
            }
        }
        Loader {
            id: appsPage
            readonly property AppsPage page: item as AppsPage
            anchors.fill: parent
            active: root.appsVisited
            visible: root.currentSection === "apps"
            onLoaded: if (root.managementAppId) page.selectForMerge(root.managementAppId)
            sourceComponent: AppsPage {
                externalBack: root.externalBack
                onExternalBackFocusRequested: root.externalBackFocusRequested()
                controller: root.controller
                selection: root.selection
                live: root.live && root.currentSection === "apps"
                onSelectionRequested: next => root.select(next)
                transform: Translate { x: appsMotion.offset }
                PageMotion { id: appsMotion; target: parent; shown: root.live && root.currentSection === "apps"; direction: root.sectionDirection }
            }
        }
        Loader {
            id: deviceManager
            readonly property DeviceHub page: item as DeviceHub
            anchors.fill: parent
            active: root.deviceManagerVisited
            visible: root.currentSection === "manageDevices"
            sourceComponent: DeviceHub {
                objectName: "digitalActivityManageDevices"
                externalBack: root.externalBack
                controller: root.controller
                live: root.live && root.currentSection === "manageDevices"
                onActivityRequested: device => root.openDeviceActivity(device)
                onBackFocusRequested: root.externalBackFocusRequested()
                onCollectorSetupRequested: root.navigate("tracking")
            }
        }
        Loader {
            id: keyboardPage
            readonly property KeyboardPage page: item as KeyboardPage
            anchors.fill: parent
            active: root.keyboardVisited
            visible: root.currentSection === "keyboard"
            onLoaded: {
                if (!root.keyboardActivityId) return;
                page.deviceId = root.keyboardActivityId;
                root.keyboardActivityId = "";
                page.refresh();
            }
            sourceComponent: KeyboardPage {
                controller: root.controller
                live: root.live && root.currentSection === "keyboard"
            }
        }
        Loader {
            id: pointingPage
            readonly property PointingPage page: item as PointingPage
            anchors.fill: parent
            active: root.pointingVisited
            visible: root.currentSection === "pointing"
            onLoaded: if (root.pointingActivityId) page.deviceId = root.pointingActivityId
            sourceComponent: PointingPage {
                controller: root.controller
                live: root.live && root.currentSection === "pointing"
            }
        }
        Loader {
            id: screensPage
            readonly property ScreensPage page: item as ScreensPage
            anchors.fill: parent
            active: root.screensVisited
            visible: root.currentSection === "screens"
            onLoaded: if (root.screenActivityId) page.deviceId = root.screenActivityId
            sourceComponent: ScreensPage {
                controller: root.controller
                live: root.live && root.currentSection === "screens"
            }
        }
        Loader {
            anchors.fill: parent
            active: root.currentSection === "tracking"
            sourceComponent: TrackingPage {
                controller: root.controller
                onWellbeingSettingsRequested: root.openSettings()
            }
        }
        Loader {
            id: networkPage
            anchors.fill: parent
            active: root.networkVisited
            visible: root.currentArea === "network"
            sourceComponent: NetworkPage {
                externalBack: root.externalBack
                controller: root.controller
                live: root.live && root.currentArea === "network"
                destination: root.networkSection.slice(7).toLowerCase()
                onDestinationRequested: section => root.navigate(section)
            }
        }
        Loader {
            id: aiPage
            anchors.fill: parent
            active: root.aiVisited
            visible: root.currentArea === "ai"
            sourceComponent: AiPage {
                externalBack: root.externalBack
                controller: root.controller
                live: root.live && root.currentArea === "ai"
                destination: root.aiSection.slice(2).toLowerCase()
                onDestinationRequested: section => root.navigate(section)
            }
        }
        Loader {
            id: archivePage
            readonly property DataPage page: item as DataPage
            anchors.fill: parent
            active: root.archiveVisited
            visible: root.currentSection === "archive"
            sourceComponent: DataPage {
                controller: root.controller
                report: root.report
                selection: root.selection
                live: root.live && root.currentSection === "archive"
                transform: Translate { x: archiveMotion.offset }
                PageMotion { id: archiveMotion; target: parent; shown: root.live && root.currentSection === "archive"; direction: root.sectionDirection }
            }
        }
    }
}
