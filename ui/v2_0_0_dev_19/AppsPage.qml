// The app catalog: every recorded app with its use so far, probable duplicates, and the ones already combined.
// Opening an app shows it on the Screen time page, so an app has one home. Depends on the catalog operations.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Ink.js" as Ink

Page {
    id: root
    objectName: "wellbeingAppsPage"
    usesPeriod: false
    signal appRequested(string appId)
    property string view: "all"
    property string search: ""
    property string sort: "time"
    property bool selecting: false
    property var chosen: []
    property string dismissing: ""
    property var searchField: null
    readonly property int most: 20
    readonly property var pairs: duplicates.report?.suggestions ?? []
    readonly property var groups: combined.report?.groups ?? []
    readonly property bool wide: width > Theme.fontSizeMedium * 46
    readonly property bool dated: width > Theme.fontSizeMedium * 27
    function tr(text) { return I18n.trFor(pluginId, text); }
    function refreshAll() { catalog.restart(); duplicates.refresh(); combined.refresh(); }
    function toggle(id) { chosen = chosen.includes(id) ? chosen.filter(value => value !== id) : chosen.length < most ? chosen.concat(id) : chosen; }
    function select(on) { selecting = on; if (!on) chosen = []; }
    function selectForMerge(id) { view = "all"; selecting = true; chosen = [id]; Qt.callLater(() => root.searchField?.focusSearch()); }
    function focusSearch() { view = "all"; Qt.callLater(() => root.searchField?.focusSearch()); return true; }
    function resetForOpening() { view = "all"; searchField?.clear(); search = ""; sort = "time"; select(false); combineSheet.close(); groupSheet.close(); list.resetScroll(); }
    function handleEscape() {
        if (selecting) { select(false); return true; }
        if (search !== "") { searchField?.clear(); return true; }
        return false;
    }

    actions: view === "all" && !selecting && catalog.total > 1 ? combineAction : null
    Component {
        id: combineAction
        DButton { objectName: "wellbeingStartSelection"; variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; iconName: "merge"; iconSize: Theme.iconSizeSmall + 2; text: root.tr("Combine apps"); onClicked: root.select(true) }
    }
    views: Component {
        SegmentedControl {
            objectName: "wellbeingCatalogViews"
            options: [{value: "all", label: root.tr("All apps")}, {value: "duplicates", label: root.pairs.length ? root.tr("Duplicates %1").arg(duplicates.report.total) : root.tr("Duplicates")}, {value: "combined", label: root.groups.length ? root.tr("Combined %1").arg(combined.report.total) : root.tr("Combined")}]
            value: root.view
            onChosen: value => { root.select(false); root.view = value; }
        }
    }
    filters: Component {
        Row {
            spacing: Theme.spacingS
            SearchBox { id: field; objectName: "wellbeingCatalogSearch"; visible: root.view === "all"; placeholder: root.tr("Search apps"); restWidth: Theme.fontSizeMedium * 11; text: root.search; Component.onCompleted: root.searchField = field; onTextChanged: root.search = text }
            FilterMenu {
                menuName: "wellbeingCatalogSort"
                visible: root.view === "all"
                label: root.tr("Order")
                filters: false
                options: [{value: "time", label: root.tr("Most used")}, {value: "recent", label: root.tr("Last used")}, {value: "name", label: root.tr("By name")}]
                value: root.sort
                onChosen: value => root.sort = value
            }
        }
    }
    CatalogPages { id: catalog; controller: root.controller; live: root.live; search: root.search; sort: root.sort }
    ReportQuery { id: duplicates; controller: root.controller; live: root.live; key: "managerSuggestions"; request: ({operation: "suggestions"}) }
    ReportQuery { id: combined; controller: root.controller; live: root.live; key: "managerGroups"; request: ({operation: "merged_groups", limit: 50}) }
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onCatalogChanged() { duplicates.refresh(); combined.refresh(); }
        function onActionCompleted(operation, result, key) { if (key === root.dismissing) { root.dismissing = ""; duplicates.refresh(); } }
        function onActionFailed(operation, message, key) { if (key === root.dismissing) root.dismissing = ""; }
    }
    CombineSheet { id: combineSheet; controller: root.controller; selection: root.selection; onCombined: { root.select(false); root.refreshAll(); } }
    GroupSheet { id: groupSheet; controller: root.controller; onFinished: root.refreshAll() }

    // ===== All apps =====
    DListView {
        id: list
        objectName: "wellbeingAppManager"
        anchors.fill: parent
        visible: root.view === "all"
        clip: true
        reuseItems: true
        fadeInitialRows: false
        model: catalog.total
        header: Item {
            x: Theme.spacingM
            width: list.width - Theme.spacingM * 2
            height: catalog.total > 0 ? Theme.fontSizeSmall + Theme.spacingM : 0
            visible: catalog.total > 0
            Caption { anchors.left: parent.left; text: catalog.total === 1 ? root.tr("1 app") : root.tr("%1 apps").arg(catalog.total) }
            Caption { visible: root.wide; anchors.right: usedHead.left; anchors.rightMargin: Theme.spacingM; width: Theme.fontSizeMedium * 11; text: root.tr("Installed as") }
            Caption { id: usedHead; anchors.right: seenHead.left; anchors.rightMargin: Theme.spacingM; width: Theme.fontSizeMedium * 5; horizontalAlignment: Text.AlignRight; text: root.tr("Total time") }
            Caption { id: seenHead; visible: root.dated; anchors.right: parent.right; anchors.rightMargin: Theme.iconSizeSmall + Theme.spacingS; width: root.dated ? Theme.fontSizeMedium * 6 : 0; horizontalAlignment: Text.AlignRight; text: root.tr("Last used") }
            Rectangle { anchors.bottom: parent.bottom; anchors.bottomMargin: Theme.spacingXS; width: parent.width; height: Theme.outlineWidth; color: Theme.withAlpha(Theme.surfaceText, Ink.line) }
        }
        delegate: Item {
            id: slot
            required property int index
            readonly property var app: catalog.row(index)
            width: list.width
            height: row.height
            Component.onCompleted: catalog.want(index)
            onIndexChanged: catalog.want(index)
            CatalogRow {
                id: row
                x: Theme.spacingM
                width: parent.width - Theme.spacingM * 2
                app: slot.app
                enabled: slot.app !== null
                wide: root.wide
                dated: root.dated
                selecting: root.selecting
                chosen: slot.app !== null && root.chosen.includes(slot.app.canonical_id)
                last: slot.index === list.count - 1
                onClicked: root.selecting ? root.toggle(slot.app.canonical_id) : root.appRequested(slot.app.canonical_id)
            }
        }
        footer: Item { width: list.width; height: tray.visible ? tray.height + Theme.spacingXL : Theme.spacingL }
        EmptyState {
            width: list.width
            visible: catalog.loaded && catalog.total === 0
            iconName: root.search ? "search_off" : "apps"
            text: root.search ? root.tr("No app matches “%1”").arg(root.search) : root.tr("Apps appear here once they have been used")
            actionText: root.search ? root.tr("Clear search") : ""
            onActivated: root.searchField.clear()
        }
    }
    // Choosing keeps its count and actions in reach wherever the list is scrolled to.
    Rectangle {
        id: tray
        objectName: "wellbeingSelectionTray"
        property real lift: root.selecting ? 1 : 0
        visible: lift > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - (height + Theme.spacingM) * lift
        width: trayRow.width + Theme.spacingL + Theme.spacingS
        height: Theme.buttonHeightS + Theme.spacingM
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: Theme.outlineWidth
        border.color: Theme.withAlpha(Theme.surfaceText, 0.34)
        Behavior on lift { enabled: !DCommon.Style.reduceMotion; Settle {} }
        Row {
            id: trayRow
            x: Theme.spacingL
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacingS
            StyledText { horizontalAlignment: Text.AlignLeft; anchors.verticalCenter: parent.verticalCenter; width: Theme.fontSizeMedium * 11; wrapMode: Text.NoWrap; text: root.chosen.length === 0 ? root.tr("Choose the same app") : root.chosen.length === 1 ? root.tr("1 chosen, pick another") : root.tr("%1 chosen").arg(root.chosen.length) }
            DButton { variant: "text"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; text: root.tr("Cancel"); onClicked: root.select(false) }
            DButton { objectName: "wellbeingReviewSelection"; buttonHeight: Theme.buttonHeightXS; text: root.tr("Combine"); enabled: root.chosen.length > 1; onClicked: combineSheet.review(root.chosen) }
        }
    }

    // ===== Duplicates and combined apps =====
    DFlickable {
        anchors.fill: list
        visible: root.view !== "all"
        clip: true
        contentWidth: width
        contentHeight: rows.implicitHeight + Theme.spacingL
        Column {
            id: rows
            x: Theme.spacingM
            width: parent.width - Theme.spacingM * 2
            spacing: root.view === "duplicates" ? Theme.spacingL : 0
            Repeater {
                model: root.view === "duplicates" ? root.pairs : []
                DuplicateRow {
                    required property var modelData
                    required property int index
                    width: rows.width
                    group: modelData
                    headed: index === 0
                    busy: root.dismissing !== ""
                    onCombineRequested: combineSheet.review(modelData.apps.map(app => app.canonical_id))
                    onKeepRequested: root.dismissing = root.controller.runAction("dismiss_suggestion", "", false, {app_ids: modelData.apps.map(app => app.canonical_id)})
                }
            }
            Repeater {
                model: root.view === "combined" ? root.groups : []
                ChoiceRow {
                    required property var modelData
                    objectName: "wellbeingMergedGroup"
                    mode: ""
                    selectable: true
                    app: modelData.app
                    text: modelData.app.name
                    detail: root.tr("Combined from %1").arg(modelData.members.length)
                    onClicked: groupSheet.edit(modelData)
                }
            }
            EmptyState {
                width: rows.width
                visible: root.view === "duplicates" ? duplicates.report !== null && root.pairs.length === 0 : combined.report !== null && root.groups.length === 0
                iconName: root.view === "duplicates" ? "done_all" : "merge"
                text: root.view === "duplicates" ? root.tr("No duplicates found") : root.tr("Combined apps appear here")
            }
        }
    }
}
