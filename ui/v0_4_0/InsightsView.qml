// Expressive wellbeing dashboard with one virtualized scroll surface; depends on the shared daemon and DMS widgets.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import "." as UI
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.ControlCenter.Widgets
import qs.Modules.Plugins
import qs.Modules.DDash
import "Presentation.js" as Format

DashTabComponent {
    id: root
    readonly property var controller: pluginService?.getGlobalVar(pluginId, "controller", null) ?? null
    property bool standalone: false
    readonly property string queryKey: standalone ? "window" : "selection"
    readonly property string selectionKey: standalone ? "windowSelection" : "selection"
    readonly property var report: controller?.results[queryKey] ?? null
    readonly property bool dayView: selection.kind === "day"
    readonly property bool allTimeView: selection.kind === "all"
    readonly property var topApp: (report?.apps ?? []).find(app => app.seconds > 0) ?? null
    property var selection: ({kind: "day", anchor: Format.dateKey(new Date())})
    property bool restored: false
    property Item navigationFocus: null
    property string searchText: ""
    readonly property int archiveFirstDay: controller?.firstDayOfWeek ?? 1
    readonly property string archiveDate: controller?.currentDate ?? ""
    readonly property var filteredApps: {
        if (!live)
            return [];
        const query = searchText.trim().toLocaleLowerCase();
        return (report?.apps ?? []).filter(app => !query || WellbeingService.appName(app.id).toLocaleLowerCase().includes(query));
    }
    focusTarget: navigationFocus ?? apps
    implicitHeight: DashMetrics.tabMinHeight
    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true
    menuActions: [{label: I18n.trFor(pluginId, "Digital Wellbeing settings"), iconName: "settings", action: () => root.openSettings()}]

    onControllerChanged: restoreSelection()
    onLiveChanged: { if (live) { restoreSelection(); refresh(); } }
    onArchiveFirstDayChanged: refresh()
    onArchiveDateChanged: refresh()
    Component.onCompleted: restoreSelection()

    Connections {
        target: root.controller
        function onArchiveChanged() { root.refresh(); }
    }

    function restoreSelection() {
        if (!controller || restored)
            return;
        restored = true;
        const saved = pluginService.loadPluginState(pluginId, selectionKey, selection);
        selection = Format.validSelection(saved, Format.dateKey(new Date())) ? saved : selection;
        refresh();
    }

    function select(next) {
        if (!Format.validSelection(next, Format.dateKey(new Date())))
            return;
        selection = next;
        pluginService?.savePluginState(pluginId, selectionKey, next);
        refresh();
    }

    function refresh() {
        if (live && controller)
            controller.requestQuery(selection, queryKey);
    }

    function openSettings() {
        if (!standalone) PopoutService.closeDankDash();
        PopoutService.openSettingsWithTab("wellbeing");
    }

    DListView {
        id: apps
        anchors.fill: parent
        clip: true
        spacing: Theme.spacingXS
        model: root.filteredApps
        reuseItems: true
        fadeInitialRows: false
        header: Column {
            id: header
            readonly property alias navigationFocus: navigation.focusTarget
            Component.onCompleted: root.navigationFocus = navigation.focusTarget
            width: apps.width
            spacing: Theme.spacingL

            Row {
                width: parent.width
                spacing: Theme.spacingM
                Rectangle {
                    id: emblem
                    width: Theme.iconSizeLarge + Theme.spacingM * 2
                    height: width
                    radius: Theme.cornerRadius
                    color: Theme.primaryContainer
                    DIcon { anchors.centerIn: parent; name: "digital_wellbeing"; size: Theme.iconSizeLarge; color: Theme.onPrimaryContainer }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - emblem.width - settingsButton.width - (windowButton.visible ? windowButton.width : 0) - parent.spacing * (windowButton.visible ? 3 : 2)
                    spacing: Theme.spacingXS
                    StyledText { width: parent.width; text: I18n.trFor(root.pluginId, "Digital Wellbeing"); font.pixelSize: Theme.fontSizeSmall; color: Theme.surfaceVariantText; elide: Text.ElideRight }
                    StyledText {
                        width: parent.width
                        text: root.selection.kind === "all" ? I18n.trFor(root.pluginId, "All time") : Format.periodLabel(root.report?.current, root.selection.kind, Qt.locale())
                        font.pixelSize: Theme.fontSizeXLarge
                        font.weight: Theme.fontWeightMedium
                        elide: Text.ElideRight
                    }
                }
                DActionButton {
                    id: windowButton
                    visible: !root.standalone
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "open_in_new"
                    tooltipText: I18n.trFor(root.pluginId, "Open Digital Wellbeing window")
                    onClicked: root.controller?.openWindow()
                }
                DActionButton {
                    id: settingsButton
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "settings"
                    tooltipText: I18n.trFor(root.pluginId, "Tracking and app limits")
                    onClicked: root.openSettings()
                }
            }

            UI.PeriodNavigation {
                id: navigation
                width: parent.width
                pluginId: root.pluginId
                selection: root.selection
                report: root.report
                today: root.archiveDate || Format.dateKey(new Date())
                onSelectionRequested: next => root.select(next)
            }

            StyledText {
                width: parent.width
                visible: !!root.controller?.errorMessage
                text: root.controller?.errorMessage ?? ""
                color: Theme.error
                wrapMode: Text.WordWrap
            }

            Grid {
                id: metrics
                width: parent.width
                columns: !root.dayView && width >= Theme.fontSizeMedium * 40 ? 3 : 1
                spacing: Theme.spacingS
                readonly property real tileWidth: (width - spacing * (columns - 1)) / columns
                readonly property real tileHeight: Math.max(total.implicitHeight, average.implicitHeight, peak.implicitHeight)
                UI.MetricTile {
                    id: total
                    width: metrics.tileWidth
                    height: metrics.tileHeight
                    label: I18n.trFor(root.pluginId, "Total screen time")
                    iconName: "schedule"
                    prominent: true
                    value: Format.compactDuration(root.report?.current.total)
                    delta: root.report?.total_delta
                    comparison: root.report?.comparison
                    omitComparison: root.allTimeView
                }
                UI.MetricTile {
                    id: average
                    visible: !root.dayView
                    width: metrics.tileWidth
                    height: metrics.tileHeight
                    label: I18n.trFor(root.pluginId, "Daily average")
                    iconName: "query_stats"
                    value: Format.compactDuration(root.report?.current.average)
                    delta: root.report?.average_delta
                    comparison: root.report?.comparison
                    omitComparison: root.allTimeView
                }
                UI.MetricTile {
                    id: peak
                    visible: !root.dayView
                    width: metrics.tileWidth
                    height: metrics.tileHeight
                    label: I18n.trFor(root.pluginId, "Highest usage")
                    iconName: "local_fire_department"
                    value: root.report?.current.peak ? Format.compactDuration(root.report.current.peak.active) : "—"
                    showDelta: false
                    detail: root.report?.current.peak ? Format.parseDate(root.report.current.peak.date).toLocaleDateString(Qt.locale(), "d MMM yyyy") : "—"
                }
            }

            UI.UsageChart {
                visible: !root.dayView
                width: parent.width
                height: visible ? implicitHeight : 0
                pluginId: root.pluginId
                live: root.live && !root.dayView
                scrollHost: apps
                period: root.selection.kind
                buckets: root.live ? Format.chartBuckets(root.report) : []
                onBucketActivated: next => root.select(next)
            }

            Row {
                visible: root.dayView && !!root.topApp
                width: parent.width
                spacing: Theme.spacingS
                CcAppIcon { appId: root.topApp?.id ?? ""; iconSize: Theme.iconSize }
                StyledText {
                    width: parent.width - Theme.iconSize - Theme.spacingS
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.topApp ? I18n.trFor(root.pluginId, "Most used: %1 · %2").arg(WellbeingService.appName(root.topApp.id)).arg(Format.compactDuration(root.topApp.seconds)) : ""
                    color: Theme.surfaceVariantText
                    elide: Text.ElideRight
                }
            }
            Row {
                width: parent.width
                spacing: Theme.spacingS
                DIcon { name: "apps"; size: Theme.iconSizeMedium; color: Theme.primary }
                StyledText { text: I18n.trFor(root.pluginId, "App usage"); font.pixelSize: Theme.fontSizeLarge; font.weight: Theme.fontWeightMedium }
                StyledText { anchors.verticalCenter: parent.verticalCenter; text: String(root.filteredApps.length); color: Theme.surfaceVariantText; font.pixelSize: Theme.fontSizeSmall }
            }
            DTextField {
                width: parent.width
                leftIconName: "search"
                placeholderText: I18n.trFor(root.pluginId, "Search apps")
                showClearButton: true
                onTextChanged: root.searchText = text
            }
            StyledText {
                width: parent.width
                visible: root.filteredApps.length === 0
                text: root.searchText ? I18n.trFor(root.pluginId, "No apps match your search") : I18n.trFor(root.pluginId, "No app usage recorded")
                color: Theme.surfaceVariantText
                horizontalAlignment: Text.AlignHCenter
            }
            Item { width: parent.width; height: Theme.spacingXS }
        }
        delegate: UI.AppUsageRow {
            required property var modelData
            required property int index
            width: apps.width
            app: modelData
            comparison: root.report?.comparison
            omitComparison: root.allTimeView
            firstInGroup: index === 0
            lastInGroup: index === root.filteredApps.length - 1
        }
        footer: Item { width: apps.width; height: Theme.spacingL }
    }
}
