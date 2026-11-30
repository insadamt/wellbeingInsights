// Sortable Today app widget; uses live rows when available and indexed archive pages otherwise.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.DDash.Overview
import "Presentation.js" as Format

Card {
    id: root
    objectName: "wellbeingTopAppsWidget"
    property var controller: null
    property var report: null
    property string metric: "screen_time"
    property bool live: false
    property var widgetOptions: ({})
    readonly property string sort: widgetOptions.sort ?? "most"
    title: I18n.trFor("wellbeingInsights", "Top apps")
    AppPageCache {
        id: cache
        controller: root.controller
        report: root.report
        live: root.live
        selection: ({kind: "day", anchor: root.controller?.currentDate})
        currentOnly: true
        sort: root.sort
        resultPrefix: "dashboardWidgetPage"
    }
    DListView {
        id: list
        objectName: "wellbeingTodayApps"
        width: parent.width
        height: parent.height
        clip: true
        spacing: Theme.spacingXS
        model: cache.total
        reuseItems: true
        fadeInitialRows: false
        delegate: DashboardCompactAppRow {
            id: appRow
            required property int index
            property bool pooled: false
            width: list.width
            app: cache.row(index) ?? ({id: "", name: I18n.trFor("wellbeingInsights", "Loading…"), seconds: 0, share: 0})
            metric: root.metric
            enabled: !!cache.row(index)
            firstInGroup: index === 0
            lastInGroup: index === list.count - 1
            Component.onCompleted: cache.requestRow(index)
            onIndexChanged: if (!pooled) cache.requestRow(index)
            ListView.onPooled: pooled = true
            ListView.onReused: { pooled = false; cache.requestRow(index); }
            Connections { target: cache; function onPagesChanged() { Qt.callLater(() => { if (root.live && !appRow.pooled && appRow.visible) cache.requestRow(appRow.index); }); } }
            onInspectRequested: appId => root.controller?.openWindow(appId)
        }
    }
    StyledText { visible: cache.total === 0; width: parent.width; text: root.report ? I18n.trFor("wellbeingInsights", "No activity recorded today") : I18n.trFor("wellbeingInsights", "Loading…"); color: root.mutedColor; wrapMode: Text.WordWrap }
}
