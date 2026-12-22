// The four network pages behind one report request: traffic, interfaces, networks and sessions. Following a network
// to its sessions keeps it as the filter there. Depends on network_query.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Page {
    id: root
    objectName: "digitalActivityNetworkPage"
    property string section: "networkOverview"
    readonly property string view: ({networkOverview: "overview", networkInterfaces: "interfaces", networkConnections: "connections", networkHistory: "history"})[section] ?? "overview"
    property string interfaceId: ""
    property string scope: "global"
    property string scopeId: ""
    property string search: ""
    property string sort: "recent"
    property int listPage: 0
    property var searchField: null
    readonly property var report: query.report?.view === view ? query.report : null
    // Period of the figures on screen; the chosen one until something has arrived.
    readonly property var shownPeriod: query.answered ?? selection
    readonly property var scopes: [{value: "global", label: tr("All networks"), icon: "public"}]
        .concat((query.report?.groups ?? []).map(group => ({value: "group:" + group.id, label: group.name, icon: group.icon})))
        .concat((query.report?.networks ?? []).map(network => ({value: "network:" + network.id, label: network.name, icon: "wifi"})))
    title: view === "interfaces" && interfaceId !== "" ? report?.interfaces.find(link => link.id === interfaceId)?.name ?? tr("Interface") : ""
    backLabel: view === "interfaces" && interfaceId !== "" ? tr("Back to Interfaces") : ""
    function tr(text) { return I18n.trFor(pluginId, text); }
    function goBack() { interfaceId = ""; scroll.contentY = 0; }
    function focusSearch() { if (view !== "connections") return false; searchField?.focusSearch(); return true; }
    function resetForOpening() { interfaceId = ""; scope = "global"; scopeId = ""; search = ""; listPage = 0; scroll.contentY = 0; sheet.close(); }
    function follow(type, identifier) { scope = type; scopeId = identifier; listPage = 0; pageRequested("networkHistory"); }
    onSectionChanged: { interfaceId = ""; scroll.contentY = 0; }
    onSelectionChanged: listPage = 0

    actions: view === "connections" && (report?.networks ?? []).filter(network => !network.group_id).length > 1 ? groupAction : null
    filters: view === "history" ? scopeFilter : view === "connections" ? searchFilter : null
    Component { id: groupAction; DButton { objectName: "digitalActivityNetworkNewGroup"; variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; iconName: "merge"; iconSize: Theme.iconSizeSmall + 2; text: root.tr("Group networks"); onClicked: sheet.edit(null) } }
    Component { id: searchFilter; SearchBox { id: field; objectName: "networkConnectionSearch"; placeholder: root.tr("Search networks"); restWidth: Theme.fontSizeMedium * 11; text: root.search; Component.onCompleted: root.searchField = field; onTextChanged: root.search = text } }
    Component {
        id: scopeFilter
        Row {
            spacing: Theme.spacingS
            FilterMenu {
                menuName: "digitalActivityNetworkHistoryScope"
                label: root.tr("Network")
                options: root.scopes
                value: root.scope === "global" ? "global" : root.scope + ":" + root.scopeId
                onChosen: value => { const parts = value.split(":"); root.scope = parts[0]; root.scopeId = parts[1] ?? ""; root.listPage = 0; }
            }
            FilterMenu {
                label: root.tr("Order")
                filters: false
                options: [{value: "recent", label: root.tr("Latest first")}, {value: "oldest", label: root.tr("Oldest first")}, {value: "duration", label: root.tr("Longest per day")}]
                value: root.sort
                onChosen: value => { root.sort = value; root.listPage = 0; }
            }
        }
    }
    ReportQuery {
        id: query
        controller: root.controller
        live: root.live
        key: "networkReport"
        // The recorder measures every five seconds; asking much more often would only show the same speed again.
        pace: root.view === "overview" || root.interfaceId !== "" ? 3000 : 5000
        request: Object.assign({}, root.selection, {operation: "network_query", view: root.view, scope: root.scope, scope_id: root.scopeId, page: root.listPage, history_sort: root.sort,
            interface_id: root.view === "interfaces" ? root.interfaceId : "", include_live: root.controller?.networkObserving === true})
    }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onNetworkChanged() { query.refresh(); }
        function onArchiveChanged() { query.refresh(); }
    }
    NetworkGroupEditor {
        id: sheet
        controller: root.controller
        networks: root.report?.networks ?? []
        icons: root.report?.icons ?? []
        onFinished: { if (root.scope === "group") { root.scope = "global"; root.scopeId = ""; } query.ask(); }
    }

    DFlickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight + Theme.spacingL
        Column {
            id: body
            x: Theme.spacingM
            width: scroll.width - Theme.spacingM * 2
            spacing: Theme.spacingXL
            Notice {
                width: parent.width
                text: query.error !== "" ? query.error : root.report && root.report.state === "unavailable" ? root.tr("Live network data is not available right now")
                    : root.report?.state === "wifi_unavailable" && root.view !== "interfaces" ? root.tr("Wi-Fi networks cannot be detected right now") : ""
                fault: query.error !== ""
                actionText: query.error !== "" ? root.tr("Try again") : ""
                onActivated: query.ask()
            }
            Loader {
                width: parent.width
                active: root.view === "overview"
                visible: active
                sourceComponent: NetworkOverview {
                    report: root.report; selection: root.shownPeriod; today: root.today; firstDay: root.firstDay; scrollHost: scroll
                    onHistoryRequested: (type, identifier) => root.follow(type, identifier)
                    onAllRequested: root.pageRequested("networkConnections")
                    onPeriodRequested: next => root.selectionRequested(next)
                }
            }
            Loader {
                width: parent.width
                active: root.view === "interfaces"
                visible: active
                sourceComponent: NetworkInterfaces {
                    report: root.report; openId: root.interfaceId; selection: root.shownPeriod; today: root.today; firstDay: root.firstDay; scrollHost: scroll
                    onInterfaceRequested: identifier => { root.interfaceId = identifier; scroll.contentY = 0; }
                    onPeriodRequested: next => root.selectionRequested(next)
                }
            }
            Loader {
                width: parent.width
                active: root.view === "connections"
                visible: active
                sourceComponent: NetworkConnections {
                    report: root.report; selection: root.shownPeriod; search: root.search
                    onHistoryRequested: (type, identifier) => root.follow(type, identifier)
                    onEditRequested: group => sheet.edit(group)
                    onSearchCleared: root.searchField?.clear()
                }
            }
            Loader {
                width: parent.width
                active: root.view === "history"
                visible: active
                sourceComponent: NetworkHistory {
                    report: root.report; selection: root.shownPeriod; today: root.today; firstDay: root.firstDay
                    onPageRequested: page => { root.listPage = page; scroll.contentY = 0; }
                }
            }
        }
    }
}
