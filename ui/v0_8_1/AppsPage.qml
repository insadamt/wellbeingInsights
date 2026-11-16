// Keeps catalog state and app inspection in one destination; depends on AppManager, shared period controls and guarded app_query results.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "ViewState.js" as ViewState

Item {
    id: root
    objectName: "wellbeingAppsPage"
    required property var controller
    property var selection: ({kind: "day", anchor: Dates.dateKey(new Date())})
    property bool live: false
    property bool detailOpen: false
    property string appId: ""
    property var report: null
    property string requestToken: ""
    property int serial: 0
    property bool loading: false
    readonly property bool wide: width >= 820
    readonly property bool inspecting: detailOpen
    readonly property int motionDuration: live && !DCommon.Style.reduceMotion ? Theme.shortDuration * 2 : 0
    signal selectionRequested(var selection)
    onSelectionChanged: refreshDetail()
    onLiveChanged: { if (live) refreshDetail(); else navigation.cancelEditor(); }
    function inspect(id) {
        if (id !== appId) report = null;
        appId = id; detailOpen = true;
        refreshDetail();
        Qt.callLater(() => details.panel?.focusBack());
    }
    function refreshDetail() {
        if (!live || !inspecting || !appId || !controller) return;
        loading = true;
        requestToken = "catalogApp:" + Date.now() + ":" + (++serial);
        controller.requestAppQuery(appId, Object.assign({}, selection, {request_token: requestToken}), "managerApp");
    }
    function closeDetail() {
        detailOpen = false; requestToken = ""; loading = false;
        if (motionDuration === 0) { appId = ""; report = null; }
        manager.focusCatalog();
    }
    function selectForMerge(id) { closeDetail(); manager.selectForMerge(id); }
    function resetForOpening() { closeDetail(); manager.resetForOpening(); }
    function handleEscape() {
        if (navigation.editorOpen) { navigation.cancelEditor(); return true; }
        if (inspecting) { closeDetail(); return true; }
        return manager.handleEscape();
    }
    Connections {
        target: root.controller
        function onResultsChanged() {
            const result = root.controller.results.managerApp;
            if (ViewState.matches(result, root.requestToken, root.appId)) { root.report = result; root.loading = false; }
        }
        function onArchiveChanged() { root.refreshDetail(); }
        function onErrorMessageChanged() { if (root.controller.errorMessage) root.loading = false; }
    }
    Column {
        id: heading
        width: parent.width
        spacing: Theme.spacingS
        StyledText { text: I18n.trFor("wellbeingInsights", "Apps"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium }
        StyledText { width: parent.width; text: I18n.trFor("wellbeingInsights", "Explore app history and manage which identities belong together."); color: Theme.surfaceVariantText; wrapMode: Text.WordWrap }
        PeriodNavigation {
            id: navigation
            width: parent.width
            visible: root.inspecting
            selection: root.selection
            report: root.report
            today: root.controller?.currentDate || Dates.dateKey(new Date())
            firstDay: root.controller?.firstDayOfWeek ?? 1
            maximumCalendarHeight: Math.max(120, Math.min(360, root.height - 300))
            live: root.live && root.inspecting
            onSelectionRequested: next => root.selectionRequested(next)
        }
        StyledText { width: parent.width; visible: !!root.controller?.errorMessage; text: root.controller?.errorMessage ?? ""; color: Theme.error; wrapMode: Text.WordWrap }
    }
    Item {
        anchors.top: heading.bottom; anchors.topMargin: Theme.spacingM
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        AppManager {
            id: manager
            width: root.wide && root.inspecting ? parent.width - 380 - Theme.spacingM : parent.width
            height: parent.height
            controller: root.controller
            selection: root.selection
            visible: root.wide || !root.inspecting
            live: root.live && visible
            onAppRequested: id => root.inspect(id)
        }
        Loader {
            id: details
            readonly property AppDetails panel: item as AppDetails
            active: root.inspecting || opacity > 0
            opacity: root.inspecting ? 1 : 0
            enabled: root.inspecting
            transform: Translate {
                x: root.inspecting ? 0 : Theme.spacingL
                Behavior on x { NumberAnimation { duration: root.motionDuration; easing.type: Easing.OutCubic } }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: root.motionDuration; easing.type: Easing.OutCubic
                    onStopped: if (!root.inspecting && details.opacity === 0) { root.appId = ""; root.report = null; }
                }
            }
            anchors.right: parent.right
            width: root.wide ? 380 : parent.width
            height: parent.height
            sourceComponent: AppDetails {
                appId: root.appId
                report: root.report
                loading: root.loading
                live: root.live && root.inspecting
                onCloseRequested: root.closeDetail()
                onPeriodRequested: next => root.selectionRequested(next)
                onMergeRequested: id => root.selectForMerge(id)
            }
        }
    }
}
