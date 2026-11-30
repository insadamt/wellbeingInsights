// Full-page app statistics and history; depends on app_query reports, shared chart, and DMS icons.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Services
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates

DCard {
    id: root
    objectName: "wellbeingAppDetails"
    property string appId: ""
    property var report: null
    property bool loading: false
    property string sourceId: ""
    property bool live: false
    property int iconRevision: 0
    property string backLabel: I18n.trFor("wellbeingInsights", "Back")
    onAppIdChanged: scroll.contentY = 0
    signal closeRequested()
    signal periodRequested(var selection)
    signal mergeRequested(string appId)
    signal sourceRequested(string sourceId)
    function focusBack() { backButton.forceActiveFocus(); }
    function sourceIcon(source) {
        if (source.icon_url)
            return "image:" + decodeURIComponent(source.icon_url.replace(/^file:\/\//, ""));
        const entry = DesktopEntries.heuristicLookup(source.raw_id);
        const resolved = Paths.getAppIcon(source.raw_id, entry) || "";
        if (resolved.startsWith("file://")) return "image:" + decodeURIComponent(resolved.substring(7));
        if (resolved.startsWith("/")) return "image:" + resolved;
        if (resolved.startsWith("image://icon/")) return decodeURIComponent(resolved.substring(13));
        return entry?.icon || source.raw_id;
    }
    Connections { target: DesktopEntries; function onApplicationsChanged() { root.iconRevision++; } }
    Connections { target: IconThemeService; function onReadyChanged() { root.iconRevision++; } function onManagedThemeChanged() { root.iconRevision++; } }
    ReportTransition { id: transition; incoming: root.report; live: root.live }
    Item {
        id: detailActions
        width: parent.width
        height: Math.max(actionButtons.implicitHeight, filterButton.visible ? filterButton.implicitHeight : 0)
        Flow {
            id: actionButtons
            anchors.left: parent.left
            anchors.right: filterButton.visible ? filterButton.left : parent.right
            anchors.rightMargin: filterButton.visible ? Theme.spacingS : 0
            spacing: Theme.spacingS
            DButton { id: backButton; maximumWidth: parent.width; wrapText: true; iconName: I18n.isRtl ? "arrow_forward" : "arrow_back"; text: I18n.trFor("wellbeingInsights", "Back"); variant: "text"; onClicked: root.closeRequested() }
            DButton { maximumWidth: parent.width; wrapText: true; text: I18n.trFor("wellbeingInsights", "Combine with another app"); iconName: "merge"; variant: "tonal"; enabled: !!root.report?.app; onClicked: root.mergeRequested(root.report.app.canonical_id) }
        }
        DButton {
            id: filterButton
            objectName: "wellbeingDetailFilterButton"
            anchors.right: parent.right
            anchors.top: parent.top
            visible: (root.report?.app?.sources?.length ?? 0) > 1
            iconName: "filter_alt"
            variant: root.sourceId ? "filled" : "tonal"
            Accessible.name: I18n.trFor("wellbeingInsights", "Filter apps")
            Accessible.description: root.sourceId ? I18n.trFor("wellbeingInsights", "Filter active") : I18n.trFor("wellbeingInsights", "All apps")
            onClicked: sourceFilter.openDropdownMenu()
        }
        DDropdown {
            id: sourceFilter
            objectName: "wellbeingDetailSourceFilter"
            showTrigger: false
            popupAnchorItem: filterButton
            focusReturnTarget: filterButton
            alignPopupRight: true
            dropdownWidth: 320
            emptyText: I18n.trFor("wellbeingInsights", "All apps")
            options: [I18n.trFor("wellbeingInsights", "All apps")].concat((root.report?.app?.sources ?? []).map(source => (source.name || source.raw_id) + " (" + source.raw_id + ")"))
            optionValues: [""].concat((root.report?.app?.sources ?? []).map(source => source.raw_id))
            optionIcons: ["apps"]
            optionImages: { root.iconRevision; return [""].concat((root.report?.app?.sources ?? []).map(source => root.sourceIcon(source))); }
            currentValue: root.sourceId
            onValueChanged: value => root.sourceRequested(value)
        }
    }
    DFlickable {
        id: scroll
        objectName: "wellbeingDetailScroll"
        anchors.top: detailActions.bottom
        anchors.topMargin: Theme.spacingM
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: true
        Column {
            id: content
            width: parent.width
            spacing: Theme.spacingM
            Row {
                width: parent.width
                spacing: Theme.spacingS
                ArchivedAppIcon { anchors.verticalCenter: parent.verticalCenter; app: root.report?.app ?? ({id: root.appId}); iconSize: Theme.iconSizeLarge }
                StyledText { width: Math.max(0, parent.width - Theme.iconSizeLarge - parent.spacing); text: root.report?.app?.name ?? root.appId; font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium; wrapMode: Text.Wrap }
            }
            Row {
                height: Theme.iconSizeSmall
                opacity: root.loading ? 1 : 0
                spacing: Theme.spacingS
                DSpinner { width: Theme.iconSizeSmall; height: width; running: root.live && root.loading }
                StyledText { text: I18n.trFor("wellbeingInsights", "Loading statistics…"); color: Theme.surfaceVariantText }
            }
            Column {
                width: parent.width
                spacing: Theme.spacingM
                opacity: transition.contentOpacity
                StatisticsCards { width: parent.width; report: transition.displayed; appMode: true }
                Loader {
                    width: parent.width; height: active ? implicitHeight : 0
                    active: !!transition.displayed && transition.displayed.period !== "day"
                    visible: active
                    sourceComponent: UsageChart {
                        live: root.live
                        period: transition.displayed?.period ?? "day"
                        metric: transition.displayed?.metric ?? "screen_time"
                        buckets: Dates.chartBuckets(transition.displayed)
                        scrollHost: scroll
                        onBucketActivated: next => root.periodRequested(next)
                    }
                }
            }
        }
    }
}
