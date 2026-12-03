// Network workspace with shared period controls and token-guarded archive requests.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "NetworkFormatDecimal.js" as Format

Item {
    id: root
    objectName: "digitalActivityNetworkPage"
    property var controller: null
    property bool live: false
    property string destination: "overview"
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property var report: null
    property string scope: "global"
    property string scopeId: ""
    property string connectionsGroup: ""
    property int page: 0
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
            page: page, include_live: controller.networkObserving === true, request_token: reportToken
        }), resultKey);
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

            StyledText {
                width: parent.width
                text: I18n.trFor("wellbeingInsights", root.titles[root.destination] ?? "Network")
                font.pixelSize: Theme.fontSizeLarge + 3
                font.weight: Theme.fontWeightMedium
                elide: Text.ElideRight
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
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                text: root.queryError || (root.report && (!root.controller?.networkObserving || root.report.state === "unavailable")
                    ? I18n.trFor("wellbeingInsights", "Live network data unavailable")
                    : root.report?.state === "wifi_unavailable" && root.destination !== "interfaces"
                    ? I18n.trFor("wellbeingInsights", "Wi-Fi detection unavailable") : "")
                wrapMode: Text.WordWrap
                color: Theme.surfaceVariantText
            }
            Loader {
                width: parent.width
                active: root.destination === "overview"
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
                sourceComponent: Column {
                    spacing: Theme.spacingXS
                    StyledText {
                        visible: (root.report?.interfaces?.length ?? 0) > 0
                        text: I18n.trFor("wellbeingInsights", "Global totals include physical interfaces")
                        color: Theme.surfaceVariantText
                    }
                    Repeater {
                        model: root.report?.interfaces ?? []
                        NetworkRow {
                            required property var modelData
                            readonly property var statuses: ({up: "Link up", down: "Link down", absent: "Unavailable", unknown: "Status unavailable"})
                            width: parent.width
                            label: modelData.name
                            iconName: modelData.kind === "wifi" ? "wifi" : "settings_ethernet"
                            subtitle: I18n.trFor("wellbeingInsights", modelData.physical ? "Physical" : "Virtual")
                                + " · " + modelData.kind + " · " + I18n.trFor("wellbeingInsights", statuses[modelData.status])
                            value: Format.pair(modelData.rx, modelData.tx)
                            detail: modelData.rate ? Format.pair(modelData.rate[0], modelData.rate[1], true) : ""
                        }
                    }
                    StyledText {
                        visible: !(root.report?.interfaces?.length)
                        text: I18n.trFor("wellbeingInsights", "No interfaces observed")
                        color: Theme.surfaceVariantText
                    }
                }
            }
            Loader {
                id: connections
                width: parent.width
                active: root.destination === "connections"
                sourceComponent: NetworkConnections {
                    groupId: root.connectionsGroup
                    onGroupIdChanged: root.connectionsGroup = groupId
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
                sourceComponent: NetworkHistory {
                    report: root.report
                    scope: root.scope
                    scopeId: root.scopeId
                    onScopeRequested: (kind, identifier) => root.selectScope(kind, identifier)
                    onPageRequested: next => { root.page = next; root.refresh(); }
                }
            }
        }
    }
}
