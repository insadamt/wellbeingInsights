// Network workspace with shared period controls and token-guarded archive requests.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates

Item {
    id: root
    objectName: "digitalActivityNetworkPage"
    property var controller: null
    property bool live: false
    property string destination: "overview"
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property var report: null
    property string interfaceId: ""
    property bool externalBack: false
    readonly property string backDestination: destination === "interfaces" && interfaceId !== ""
        ? I18n.trFor("wellbeingInsights", "Back to Interfaces")
        : destination === "connections" && externalBack ? (connections.item?.backDestination ?? "") : ""
    property string interfaceStatus: "all"
    property string scope: "global"
    property string scopeId: ""
    property string connectionsGroup: ""
    property int page: 0
    property string historySort: "recent"
    readonly property var historyScopes: [{key: "global", icon: "public", name: I18n.trFor("wellbeingInsights", "All networks")}]
        .concat((report?.groups ?? []).map(group => ({key: "group:" + group.id, name: group.name, icon: group.icon})))
        .concat((report?.networks ?? []).map(network => ({key: "network:" + network.id, name: network.name, icon: network.icon})))
    property string actionToken: ""
    property string actionError: ""
    property string queryError: ""
    property string reportToken: ""
    property int serial: 0
    property bool loaded: false
    readonly property string resultKey: "networkReport"
    readonly property string today: controller?.currentDate || Dates.dateKey(new Date())
    readonly property int firstDay: controller?.firstDayOfWeek ?? 1
    readonly property var titles: ({overview: "Overview", interfaces: "Interfaces", connections: "Connections", history: "History"})
    signal destinationRequested(string section)

    Component.onCompleted: { lastDate = today; loaded = true; refresh(); }
    onControllerChanged: refresh()
    onLiveChanged: { if (live) refresh(); else sampleRefresh.stop(); }
    onTodayChanged: {
        if (loaded && selection.anchor === lastDate) selection = {kind: selection.kind, anchor: today};
        lastDate = today;
        refresh();
    }
    property string lastDate: ""
    onFirstDayChanged: refresh()
    onDestinationChanged: {
        interfaceId = "";
        report = null;
        reportToken = "";
        queryError = "";
        scroll.contentY = 0;
        refresh();
    }

    function refresh() {
        if (!loaded || !live || !controller) return;
        reportToken = "network:" + Date.now() + ":" + (++serial);
        controller.requestOperation(Object.assign({}, selection, {
            operation: "network_query", view: destination, scope: scope, scope_id: scopeId,
            interface_id: destination === "interfaces" ? interfaceId : "",
            page: page, history_sort: historySort, include_live: controller.networkObserving === true, request_token: reportToken
        }), resultKey);
    }
    function openInterface(identifier) {
        if (interfaceId === identifier) return;
        interfaceId = identifier;
        scroll.contentY = 0;
        refresh();
    }
    function select(next) {
        if (!Dates.validSelection(next, today)) return;
        selection = next;
        page = 0;
        report = null;
        refresh();
    }
    function selectScope(kind, identifier) {
        if (scope === kind && scopeId === identifier) return;
        scope = kind;
        scopeId = identifier;
        page = 0;
        if (destination === "history") refresh();
    }
    function openHistory(kind, identifier) {
        selectScope(kind, identifier);
        destinationRequested("networkHistory");
    }
    function editGroup(operation, draft) {
        if (!controller || actionToken !== "") return;
        actionError = "";
        actionToken = controller.runAction(operation, "", false, draft);
    }
    function handleEscape() {
        if (period.editorOpen) { period.cancelEditor(); return true; }
        if (destination === "interfaces" && interfaceId !== "") { openInterface(""); return true; }
        return connections.item?.handleEscape() ?? false;
    }

    Timer {
        id: sampleRefresh
        interval: 650
        onTriggered: root.refresh()
    }
    Connections {
        target: root.controller
        function onResultsChanged() {
            const next = root.controller?.results?.[root.resultKey];
            if (root.live && root.reportToken && next?.request_token === root.reportToken) {
                root.queryError = "";
                root.report = next;
            }
        }
        function onNetworkChanged() { if (root.live && !sampleRefresh.running && !connections.item?.editing) sampleRefresh.start(); }
        function onArchiveChanged() { if (root.live && !root.controller?.results?.[root.resultKey]) root.refresh(); }
        function onActionCompleted(operation, result, token) {
            if (token !== root.actionToken) return;
            root.actionToken = "";
            if (connections.item) {
                connections.item.editing = false;
                connections.item.groupId = operation === "network_group_remove" ? "" : result.group_id;
            }
            if (operation === "network_group_remove" && root.scope === "group" && root.scopeId === result.group_id)
                root.selectScope("global", "");
            root.refresh();
        }
        function onActionFailed(operation, message, token) {
            if (operation === "network_query" && token === root.reportToken) root.queryError = message;
            if (token === root.actionToken) { root.actionToken = ""; root.actionError = message; }
        }
    }

    DFlickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight

        Column {
            id: body
            width: scroll.width
            spacing: Theme.spacingM

            RowLayout {
                width: parent.width
                spacing: Theme.spacingS
                ActivityBackButton {
                    visible: !root.externalBack && root.backDestination !== ""
                    destinationLabel: root.backDestination
                    onClicked: root.openInterface("")
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.destination === "interfaces" && root.interfaceId
                        ? (root.report?.interfaces?.find(link => link.id === root.interfaceId)?.name ?? I18n.trFor("wellbeingInsights", "Interface"))
                        : I18n.trFor("wellbeingInsights", root.titles[root.destination] ?? "Network")
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeXLarge
                    font.weight: Theme.fontWeightMedium
                    elide: Text.ElideRight
                }
                DButton {
                    objectName: "digitalActivityNetworkNewGroup"
                    visible: root.destination === "connections" && connections.item !== null
                        && !connections.item.editing && connections.item.groupId === ""
                    enabled: connections.item?.canCreate ?? false
                    text: I18n.trFor("wellbeingInsights", "New group")
                    iconName: "add"
                    variant: "filled"
                    buttonHeight: Theme.buttonHeightXS
                    onClicked: connections.item?.beginEdit()
                }
            }
            PeriodNavigation {
                id: period
                width: parent.width
                compactSelector: true
                today: root.today
                firstDay: root.firstDay
                selection: root.selection
                report: root.report
                live: root.live
                maximumCalendarHeight: Math.max(240, Math.min(460, root.height - 150))
                onSelectionRequested: next => root.select(next)
                filters: [
                    DDropdown {
                        objectName: "digitalActivityNetworkHistoryScope"
                        visible: root.destination === "history"
                        Accessible.name: I18n.trFor("wellbeingInsights", "Network")
                        text: ""
                        dropdownWidth: Math.min(182, root.width * 0.49)
                        width: dropdownWidth
                        optionValues: root.historyScopes.map(scope => scope.key)
                        options: root.historyScopes.map(scope => scope.name)
                        optionIcons: root.historyScopes.map(scope => scope.icon)
                        enableFuzzySearch: true
                        currentValue: root.scope === "global" ? "global" : root.scope + ":" + root.scopeId
                        onValueChanged: value => {
                            const parts = value.split(":");
                            root.selectScope(parts[0], parts[1] ?? "");
                        }
                    },
                    DDropdown {
                        objectName: "networkInterfaceStatus"
                        visible: root.destination === "interfaces" && root.interfaceId === ""
                        Accessible.name: I18n.trFor("wellbeingInsights", "Filter by link status")
                        text: ""
                        dropdownWidth: Math.min(140, root.width * 0.41)
                        width: dropdownWidth
                        optionValues: ["all", "up", "down", "absent", "unknown"]
                        options: ["All", "Link up", "Link down", "Unavailable", "Status unavailable"].map(label => I18n.trFor("wellbeingInsights", label))
                        currentValue: root.interfaceStatus
                        onValueChanged: value => root.interfaceStatus = value
                    }
                ]
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                text: root.queryError || (root.report && (!root.controller?.networkObserving || root.report.state === "unavailable")
                    ? I18n.trFor("wellbeingInsights", "Live network data unavailable")
                    : root.report?.state === "wifi_unavailable" && root.destination !== "interfaces"
                    ? I18n.trFor("wellbeingInsights", "Wi-Fi detection unavailable") : "")
                wrapMode: Text.WordWrap
                color: Theme.withAlpha(Theme.surfaceText, 0.62)
            }
            Loader {
                width: parent.width
                active: root.destination === "overview"
                visible: active
                sourceComponent: NetworkOverview {
                    report: root.report
                    period: root.selection.kind
                    live: root.live
                    scrollHost: scroll
                    onHistoryRequested: (kind, identifier) => root.openHistory(kind, identifier)
                }
            }
            Loader {
                width: parent.width
                active: root.destination === "interfaces"
                visible: active
                sourceComponent: NetworkInterfaces {
                    report: root.report
                    status: root.interfaceStatus
                    selectedId: root.interfaceId
                    period: root.selection.kind
                    live: root.live
                    scrollHost: scroll
                    onInterfaceRequested: identifier => root.openInterface(identifier)
                }
            }
            Loader {
                id: connections
                width: parent.width
                active: root.destination === "connections"
                visible: active
                sourceComponent: NetworkConnections {
                    period: root.selection.kind
                    groupId: root.connectionsGroup
                    externalBack: root.externalBack
                    onGroupIdChanged: { root.connectionsGroup = groupId; scroll.contentY = 0; }
                    onEditingChanged: if (editing) scroll.contentY = 0
                    report: root.report
                    busy: root.actionToken !== ""
                    actionError: root.actionError
                    onHistoryRequested: (kind, identifier) => root.openHistory(kind, identifier)
                    onSaveRequested: draft => root.editGroup("network_group_save", draft)
                    onRemoveRequested: identifier => root.editGroup("network_group_remove", {group_id: identifier})
                }
            }
            Loader {
                width: parent.width
                active: root.destination === "history"
                visible: active
                sourceComponent: NetworkHistory {
                    report: root.report
                    period: root.selection.kind
                    sortBy: root.historySort
                    onSortRequested: next => { root.historySort = next; root.page = 0; root.refresh(); }
                    onPageRequested: next => { root.page = next; root.refresh(); }
                }
            }
        }
    }
}
