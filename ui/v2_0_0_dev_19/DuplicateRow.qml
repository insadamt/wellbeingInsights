// Entries that are probably one app, as one question: how each is installed and how much it was used, then combine
// them or keep them apart. Their names match, so the lines name the installation instead.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Presentation.js" as Dates
import "Sources.js" as Sources

Column {
    id: root
    // {apps: [most used, …], reason}
    property var group: null
    property bool headed: true
    property bool busy: false
    readonly property var apps: group?.apps ?? []
    signal combineRequested()
    signal keepRequested()
    spacing: Theme.spacingXS
    function tr(text) { return I18n.trFor("wellbeingInsights", text); }
    function describe(app) { return app.sources.length > 1 ? tr("Combined from %1").arg(app.sources.length) : Sources.describe(app.sources[0], value => tr(value)); }

    SectionTitle {
        width: parent.width
        title: Sources.title(root.apps[0])
        count: root.tr("%1 entries").arg(root.apps.length)
        DButton { objectName: "wellbeingDismissSuggestion"; variant: "text"; textColor: Theme.withAlpha(Theme.surfaceText, 0.8); buttonHeight: Theme.buttonHeightXS; text: root.tr("Keep apart"); enabled: !root.busy; onClicked: root.keepRequested() }
        DButton { objectName: "wellbeingReviewSuggestion"; variant: "tonal"; textColor: Theme.surfaceText; buttonHeight: Theme.buttonHeightXS; text: root.tr("Combine"); enabled: !root.busy; onClicked: root.combineRequested() }
    }
    DataTable {
        width: parent.width
        headed: root.headed
        columns: [{label: root.tr("Installed as"), sortable: false}, {label: root.tr("Total time"), width: 6, sortable: false}, {label: root.tr("Last used"), width: 7.5, priority: 1, sortable: false}]
        rows: root.apps.map(app => ({id: app.canonical_id, app: app, muted: !app.seconds,
            cells: [root.describe(app), app.seconds ? Dates.compactDuration(app.seconds) : "—", app.last_used ? Dates.parseDate(app.last_used)?.toLocaleDateString(Qt.locale(), "d MMM yyyy") ?? "—" : root.tr("never")]}))
    }
}
