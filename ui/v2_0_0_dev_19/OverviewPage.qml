// A period at one look: every source on one time axis, then the apps and models it went to. Depends on overview_query.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai
import "Presentation.js" as Dates
import "Sources.js" as Sources

Page {
    id: root
    objectName: "digitalActivityOverview"
    signal appRequested(string appId)
    signal restoreRequested()
    readonly property var report: query.report
    // Period of the figures on screen; the chosen one until something has arrived.
    readonly property var shownPeriod: query.answered ?? selection
    readonly property var liveToday: shownPeriod.kind === "day" && shownPeriod.anchor === today ? controller?.todaySnapshot ?? null : null
    readonly property bool narrow: width < Theme.fontSizeMedium * 44
    readonly property var apps: liveToday ? liveToday.apps.filter(app => app.seconds > 0).slice(0, 6) : (report?.apps ?? []).filter(app => app.seconds > 0)
    readonly property real busiestModel: Math.max(1, ...(report?.models ?? []).map(model => model.tokens ?? 0))
    function tr(text) { return I18n.trFor(pluginId, text); }
    function resetForOpening() { scroll.contentY = 0; }

    OverviewReport { id: query; controller: root.controller; live: root.live; selection: root.selection }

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

            // Restoring belongs before the first use: it replaces what a computer has recorded so far.
            Notice {
                objectName: "digitalActivityFirstDay"
                width: parent.width
                text: root.report?.starts_today ? root.tr("Recording starts today.") : ""
                actionText: root.tr("Restore a backup")
                onActivated: root.restoreRequested()
            }
            TrackBoard {
                width: parent.width
                report: root.report
                liveToday: root.liveToday
                selection: root.shownPeriod
                today: root.today
                firstDay: root.firstDay
                narrow: root.narrow
                barsX: root.narrow ? Math.max(width * 0.36, Theme.fontSizeMedium * 9.4) : Math.round(Math.max(Theme.fontSizeMedium * 26, width * 0.42))
                scrollHost: scroll
                onPageRequested: page => root.pageRequested(page)
                onSelectionRequested: next => root.selectionRequested(next)
            }

            // ===== What it went to =====
            Grid {
                width: parent.width
                columns: root.narrow ? 1 : 2
                columnSpacing: Theme.spacingXL * 2
                rowSpacing: Theme.spacingXL
                Column {
                    width: root.narrow ? parent.width : Math.round((parent.width - Theme.spacingXL * 2) * 0.56)
                    spacing: Theme.spacingS
                    visible: root.apps.length > 0
                    SectionTitle {
                        width: parent.width
                        title: root.tr("Top apps")
                        LinkButton { text: root.tr("Open Screen time"); onClicked: root.pageRequested("insights") }
                    }
                    RankList {
                        objectName: "digitalActivityTopApps"
                        width: parent.width
                        opens: true
                        rows: root.apps.map(app => ({id: app.canonical_id ?? app.id, label: Sources.title(app), app: app, value: Dates.compactDuration(app.seconds), share: app.seconds / Math.max(1, root.apps[0].seconds)}))
                        onOpened: row => root.appRequested(row.id)
                    }
                }
                Column {
                    width: root.narrow ? parent.width : Math.round((parent.width - Theme.spacingXL * 2) * 0.44)
                    spacing: Theme.spacingS
                    visible: (root.report?.models ?? []).length > 0
                    SectionTitle {
                        width: parent.width
                        title: root.tr("Top models")
                        LinkButton { text: root.tr("Open Models"); onClicked: root.pageRequested("aiModels") }
                    }
                    RankList {
                        objectName: "digitalActivityTopModels"
                        width: parent.width
                        opens: true
                        rows: (root.report?.models ?? []).map(model => ({id: model.model, label: model.model, logo: Ai.agentLogo(model.provider), icon: "neurology", value: Ai.tokens(model.tokens), share: (model.tokens ?? 0) / root.busiestModel}))
                        onOpened: root.pageRequested("aiModels")
                    }
                }
            }
        }
    }
}
