// The app shell: sidebar, header, shared period bar and one persistent host per page. It owns where you are and which
// period is shown; pages only describe their title, actions and filters, so the frame never moves between them.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Services
import "Pages.js" as Pages
import "Presentation.js" as Dates
import "Status.js" as Status

FocusScope {
    id: root
    property string pluginId: "wellbeingInsights"
    property var pluginService: null
    property bool live: false
    // Width the window's own buttons take at the top right.
    property real windowControlsWidth: 0
    readonly property string queryKey: "window"
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    readonly property string today: controller?.currentDate || Dates.dateKey(new Date())
    readonly property int firstDay: controller?.firstDayOfWeek ?? 1
    property string currentSection: "overview"
    readonly property string currentArea: Pages.groupOf(currentSection)
    property var selection: ({kind: "day", anchor: today})
    property string lastToday: ""
    property int direction: 1
    // {page, from, label} while a page was opened from another one and Back should return there.
    property var trail: null
    readonly property bool compact: width < Theme.fontSizeMedium * 58
    // Follows `built` because a repeater announces its count before its items can be found.
    readonly property Page page: { hosts.built; return hostAt(currentSection)?.item as Page ?? null; }
    readonly property bool returning: trail !== null && trail.page === currentSection
    readonly property string backDestination: returning ? trail.label : page?.backLabel ?? ""
    readonly property real headerHeight: Theme.buttonHeightXS + Theme.windowInset * 2
    readonly property bool typing: (root.Window.window?.activeFocusItem?.cursorPosition ?? null) !== null
    readonly property alias periodBar: periodBar
    focus: true
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true
    function tr(text) { return I18n.trFor(pluginId, text); }

    onTodayChanged: {
        // Midnight moves a view that was following today; any other choice stays where it is.
        if (lastToday !== "" && selection.anchor === lastToday) selection = Object.assign({}, selection, {anchor: today});
        lastToday = today;
    }
    Component.onCompleted: lastToday = today

    // ============================================================
    // Navigation
    // ============================================================
    function hostAt(section) {
        const name = Pages.hostOf(section);
        for (let index = 0; index < hosts.count; index++) if (hosts.itemAt(index)?.modelData.name === name) return hosts.itemAt(index);
        return null;
    }
    function navigate(section) {
        const next = Pages.resolve(section);
        if (!Pages.exists(next) || next === currentSection) return;
        periodBar.closePicker();
        direction = Pages.ORDER.indexOf(next) > Pages.ORDER.indexOf(currentSection) ? 1 : -1;
        if (trail !== null && trail.page !== next) trail = null;
        currentSection = next;
        hostAt(next).visit();
    }
    function select(next) { if (Dates.validSelection(next, today)) selection = next; }
    function beginOpening() {
        periodBar.closePicker();
        trail = null;
        selection = {kind: "day", anchor: today};
        currentSection = "overview";
        for (let index = 0; index < hosts.count; index++) (hosts.itemAt(index).item as Page)?.resetForOpening();
        hostAt("overview").visit();
        forceActiveFocus();
    }
    function goBack() {
        if (!returning) { page?.goBack(); return; }
        const from = trail.from;
        // The page that was opened on the way closes too, so visiting it later starts at its own list.
        if ((page?.backLabel ?? "") !== "") page.goBack();
        trail = null;
        navigate(from);
    }
    function openApp(appId) {
        if (!appId) return;
        const from = currentSection;
        navigate("insights");
        page.openApp(appId);
        if (from !== "insights") trail = {page: "insights", from: from, label: tr("Back to %1").arg(tr(Pages.PAGES[from].label))};
    }
    function combineApp(appId) { navigate("apps"); page.selectForMerge(appId); }
    // A device page opened from the device list keeps a way back to that device.
    function openDeviceActivity(device) {
        if (!device?.id) return;
        const section = device.kind === "keyboard" ? "keyboard" : device.kind === "screen" ? "screens" : "pointing";
        navigate(section);
        page.showDevice(device.id);
        trail = {page: section, from: "manageDevices", label: tr("Back to device")};
    }
    function restoreBackup() { navigate("settings"); page.chooseBackup(); }
    function openSettings() { PopoutService.openSettingsWithTab("wellbeing"); }
    function handleEscape() {
        if (periodBar.pickerOpen) { periodBar.closePicker(); return true; }
        if (returning) { goBack(); return true; }
        return page?.handleEscape() ?? false;
    }
    Keys.onEscapePressed: event => event.accepted = root.handleEscape()

    // ============================================================
    // Keyboard: letters choose the period, brackets step it, Ctrl+Tab walks the pages
    // ============================================================
    component Key: Shortcut { enabled: root.live && !root.typing && (root.page?.usesPeriod ?? false) }
    Key { sequence: "D"; onActivated: periodBar.choose("day") }
    Key { sequence: "W"; onActivated: periodBar.choose("week") }
    Key { sequence: "M"; onActivated: periodBar.choose("month") }
    Key { sequence: "Y"; onActivated: periodBar.choose("year") }
    Key { sequence: "A"; onActivated: periodBar.choose("all") }
    Key { sequence: "T"; onActivated: periodBar.goToPresent() }
    Key { sequence: "["; onActivated: periodBar.step(-1) }
    Key { sequence: "]"; onActivated: periodBar.step(1) }
    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; enabled: root.live; onActivated: root.navigate(Pages.neighbour(root.currentSection, 1)) }
    Shortcut { sequences: ["Ctrl+Shift+Tab", "Ctrl+PgUp"]; enabled: root.live; onActivated: root.navigate(Pages.neighbour(root.currentSection, -1)) }
    Shortcut { sequences: ["Alt+Left"]; enabled: root.live && root.backDestination !== ""; onActivated: root.goBack() }
    Shortcut { sequences: [StandardKey.Find]; enabled: root.live; onActivated: root.page?.focusSearch() }

    FocusFollower { scope: stage }

    // ============================================================
    // Frame
    // ============================================================
    Row {
        id: brand
        anchors.left: sidebar.left
        anchors.leftMargin: root.compact ? (sidebar.width - mark.width) / 2 : Theme.spacingM
        height: root.headerHeight
        spacing: Theme.spacingS
        DIcon { id: mark; anchors.verticalCenter: parent.verticalCenter; name: "digital_wellbeing"; size: Theme.iconSizeMedium; color: Theme.primary }
        StyledText {
            visible: !root.compact
            anchors.verticalCenter: parent.verticalCenter
            text: root.tr("Digital Activity")
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.NoWrap
        }
    }
    Sidebar {
        id: sidebar
        anchors.left: parent.left
        anchors.leftMargin: Theme.spacingM
        y: root.headerHeight
        width: implicitWidth
        height: root.height - y - Theme.spacingM
        page: root.currentSection
        compact: root.compact
        alerts: Status.alerts(root.controller, text => root.tr(text))
        onRequested: page => root.navigate(page)
    }

    Item {
        id: stage
        anchors.left: sidebar.right
        anchors.leftMargin: root.compact ? Theme.spacingM : Theme.spacingXL
        anchors.right: parent.right
        anchors.rightMargin: root.compact ? Theme.spacingM : Theme.spacingXL
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        Item {
            id: header
            anchors.left: parent.left
            width: parent.width - Math.max(0, root.windowControlsWidth - stage.anchors.rightMargin)
            height: root.headerHeight
            Row {
                id: heading
                anchors.left: parent.left
                height: parent.height
                spacing: Theme.spacingS
                // An emptied loader keeps its last width, so only a loaded one takes room.
                width: Math.max(0, parent.width - (pageActions.active ? pageActions.width + Theme.spacingM : 0))
                ActivityBackButton {
                    id: back
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.backDestination !== ""
                    destinationLabel: root.backDestination
                    onClicked: root.goBack()
                }
                Loader {
                    id: markLoader
                    anchors.verticalCenter: parent.verticalCenter
                    active: (root.page?.mark ?? null) !== null
                    visible: active
                    sourceComponent: root.page?.mark ?? null
                }
                StyledText {
                    horizontalAlignment: Text.AlignLeft
                    objectName: "digitalActivityPageTitle"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - (back.visible ? back.width + parent.spacing : 0) - (markLoader.visible ? markLoader.width + parent.spacing : 0))
                    text: root.page?.title || root.tr(Pages.PAGES[root.currentSection][root.compact ? "label" : "title"])
                    font.pixelSize: Theme.fontSizeXLarge
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.NoWrap
                    textFormat: Text.PlainText
                    Accessible.role: Accessible.Heading
                }
            }
            Loader {
                id: pageActions
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                active: (root.page?.actions ?? null) !== null
                sourceComponent: root.page?.actions ?? null
                onLoaded: item.terse = Qt.binding(() => header.width < Theme.fontSizeMedium * 26)
            }
        }
        PeriodBar {
            id: periodBar
            anchors.top: header.bottom
            width: parent.width
            showsPeriod: root.page?.usesPeriod ?? true
            views: root.page?.views ?? null
            visible: showsPeriod || views !== null || filters !== null
            pluginId: root.pluginId
            selection: root.selection
            today: root.today
            firstDay: root.firstDay
            filters: root.page?.filters ?? null
            onSelectionRequested: next => root.select(next)
        }

        Item {
            id: body
            anchors.top: periodBar.visible ? periodBar.bottom : header.bottom
            anchors.topMargin: periodBar.visible ? Theme.spacingL : Theme.spacingXS
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            Repeater {
                id: hosts
                property int built: 0
                onItemAdded: built++
                model: [
                    {name: "overview", type: overviewPage}, {name: "insights", type: screenTimePage}, {name: "apps", type: appsPage},
                    {name: "keyboard", type: keyboardPage}, {name: "pointing", type: pointingPage}, {name: "screens", type: screensPage},
                    {name: "manageDevices", type: devicesPage}, {name: "network", type: networkPage}, {name: "ai", type: aiPage}, {name: "settings", type: settingsPage}
                ]
                Loader {
                    id: host
                    required property var modelData
                    readonly property bool current: Pages.hostOf(root.currentSection) === modelData.name
                    // Pages are built on their first visit and kept, so returning to one is immediate.
                    function visit() { active = true; }
                    active: false
                    visible: current
                    anchors.fill: parent
                    sourceComponent: modelData.type
                    transform: Translate { y: motion.offset }
                    PageMotion { id: motion; target: host; shown: root.live && host.current && host.item !== null; direction: root.direction }
                    onLoaded: {
                        const page = item as Page;
                        page.pluginId = root.pluginId;
                        page.controller = Qt.binding(() => root.controller);
                        page.live = Qt.binding(() => root.live && host.current);
                        page.selection = Qt.binding(() => root.selection);
                        page.today = Qt.binding(() => root.today);
                        page.firstDay = Qt.binding(() => root.firstDay);
                        page.selectionRequested.connect(next => root.select(next));
                        page.pageRequested.connect(section => root.navigate(section));
                    }
                }
            }
        }
    }

    // ============================================================
    // Pages
    // ============================================================
    Component { id: overviewPage; OverviewPage { onAppRequested: appId => root.openApp(appId); onRestoreRequested: root.restoreBackup() } }
    Component { id: screenTimePage; ScreenTimePage { onCombineRequested: appId => root.combineApp(appId) } }
    Component { id: appsPage; AppsPage { onAppRequested: appId => root.openApp(appId) } }
    Component { id: keyboardPage; KeyboardPage {} }
    Component { id: pointingPage; PointingPage {} }
    Component { id: screensPage; ScreensPage {} }
    Component { id: devicesPage; DevicesPage { onActivityRequested: device => root.openDeviceActivity(device) } }
    Component { id: networkPage; NetworkPage { section: root.currentArea === "network" ? root.currentSection : "networkOverview" } }
    Component { id: aiPage; AiPage { section: root.currentArea === "ai" ? root.currentSection : "aiOverview" } }
    Component { id: settingsPage; SettingsPage { onWellbeingSettingsRequested: root.openSettings() } }
}
