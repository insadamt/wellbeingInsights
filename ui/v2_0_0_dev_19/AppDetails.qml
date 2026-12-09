// Full-page app statistics, source filter chips, and history; depends on app_query reports and shared chart.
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
    readonly property var sources: report?.app?.sources ?? []
    readonly property var activeSource: sources.find(source => source.raw_id === sourceId) ?? null
    onAppIdChanged: scroll.contentY = 0
    signal periodRequested(var selection)
    signal mergeRequested(string appId)
    signal sourceRequested(string sourceId)
    color: "transparent"
    border.width: 0
    function baseSourceLabel(source) {
        const name = source.name || source.raw_id;
        const installations = {native: "Native", flatpak: "Flatpak", appimage: "AppImage", snap: "Snap", web: "Web"};
        const editions = {beta: "Beta", development: "Development", dev: "Development", nightly: "Nightly"};
        const type = installations[String(source.source || "").toLowerCase()];
        const edition = editions[String(source.edition || "").toLowerCase()];
        const qualifiers = [type, edition].filter(value => !!value).map(value => I18n.trFor("wellbeingInsights", value));
        return qualifiers.length ? name + " · " + qualifiers.join(" · ") : name;
    }
    function sourceLabel(source) {
        const label = baseSourceLabel(source);
        return sources.filter(other => baseSourceLabel(other) === label).length > 1
            ? label + " (" + source.raw_id + ")" : label;
    }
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
        objectName: "wellbeingDetailActions"
        width: parent.width
        readonly property bool stacked: width < Theme.fontSizeMedium * 41
        readonly property real gap: Theme.spacingS
        height: identity.height + (stacked && filterButton.visible ? gap + filterButton.height : 0)

        Row {
            id: identity
            width: Math.max(0, detailActions.width - menuButton.width - detailActions.gap
                - (!detailActions.stacked && filterButton.visible ? filterButton.width + detailActions.gap : 0))
            spacing: detailActions.gap
            layoutDirection: I18n.isRtl ? Qt.RightToLeft : Qt.LeftToRight
            ArchivedAppIcon {
                anchors.verticalCenter: parent.verticalCenter
                app: root.report?.app ?? ({id: root.appId})
                iconSize: Theme.iconSizeLarge
            }
            Column {
                width: Math.max(0, identity.width - Theme.iconSizeLarge - identity.spacing)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.spacingXS
                StyledText {
                    width: parent.width
                    text: root.report?.app?.name ?? root.appId
                    font.pixelSize: detailActions.stacked ? Theme.fontSizeLarge : Theme.fontSizeXXLarge
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.Wrap
                }
                StyledText {
                    width: parent.width
                    visible: root.sources.length > 1
                    text: I18n.trFor("wellbeingInsights", "Merged from %1 sources").arg(root.sources.length)
                    color: Theme.withAlpha(Theme.surfaceText, 0.62)
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                }
            }
        }
        DActionButton {
            id: menuButton
            anchors.right: parent.right
            y: Math.max(0, (identity.height - height) / 2)
            iconName: "more_horiz"
            enabled: !!root.report?.app
            tooltipText: I18n.trFor("wellbeingInsights", "App actions")
            Accessible.name: tooltipText
            onClicked: appActions.openDropdownMenu()
        }
        DButton {
            id: filterButton
            objectName: "wellbeingDetailFilterButton"
            visible: root.sources.length > 1
            anchors.right: parent.right
            anchors.rightMargin: detailActions.stacked ? 0 : menuButton.width + detailActions.gap
            y: detailActions.stacked ? identity.height + detailActions.gap : Math.max(0, (identity.height - height) / 2)
            iconName: "expand_more"
            text: root.sourceId
                ? (root.activeSource ? root.baseSourceLabel(root.activeSource) : root.sourceId)
                : I18n.trFor("wellbeingInsights", "All sources")
            maximumWidth: detailActions.stacked ? parent.width : parent.width * 0.34
            wrapText: detailActions.stacked
            buttonHeight: Theme.buttonHeightXS
            variant: root.sourceId ? "filled" : "tonal"
            tooltipText: root.activeSource ? root.sourceLabel(root.activeSource) : I18n.trFor("wellbeingInsights", "Filter by source")
            Accessible.name: I18n.trFor("wellbeingInsights", "Filter by source")
            Accessible.description: tooltipText
            onClicked: sourceFilter.openDropdownMenu()
        }
    }
    DDropdown {
        id: appActions
        showTrigger: false
        popupAnchorItem: menuButton
        focusReturnTarget: menuButton
        alignPopupRight: true
        dropdownWidth: Math.min(260, detailActions.width)
        options: [I18n.trFor("wellbeingInsights", "Combine with another app")]
        optionValues: ["combine"]
        onValueChanged: value => {
            currentValue = "";
            if (value === "combine" && root.report?.app) root.mergeRequested(root.report.app.canonical_id);
        }
    }
    DDropdown {
        id: sourceFilter
        objectName: "wellbeingDetailSourceFilter"
        showTrigger: false
        popupAnchorItem: filterButton
        focusReturnTarget: filterButton
        alignPopupRight: true
        dropdownWidth: Math.min(320, detailActions.width)
        emptyText: I18n.trFor("wellbeingInsights", "All sources")
        options: [I18n.trFor("wellbeingInsights", "All sources")].concat(root.sources.map(source => root.sourceLabel(source)))
        optionValues: [""].concat(root.sources.map(source => source.raw_id))
        optionIcons: ["apps"]
        optionImages: { root.iconRevision; return [""].concat(root.sources.map(source => root.sourceIcon(source))); }
        currentValue: root.sourceId
        onValueChanged: value => root.sourceRequested(value)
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
                visible: root.loading
                height: visible ? Theme.iconSizeSmall : 0
                spacing: Theme.spacingS
                DSpinner { width: Theme.iconSizeSmall; height: width; running: root.live && root.loading }
                StyledText { text: I18n.trFor("wellbeingInsights", "Loading statistics…"); color: Theme.withAlpha(Theme.surfaceText, 0.62) }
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
