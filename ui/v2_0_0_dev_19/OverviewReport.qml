// The report behind the five tracks, asked again as any of its sources records. Shared by the overview page and the
// dashboard. Depends on overview_query.
import QtQuick

ReportQuery {
    id: root
    property var selection: ({kind: "day", anchor: ""})
    key: "overviewReport"
    pace: 10000
    keeps: 60000
    request: Object.assign({operation: "overview_query"}, selection)
    Connections {
        target: root.controller
        ignoreUnknownSignals: true
        function onArchiveChanged() { root.refresh(); }
        function onKeyboardChanged() { root.refresh(); }
        function onPointingChanged() { root.refresh(); }
        function onScreensChanged() { root.refresh(); }
        function onNetworkChanged() { root.refresh(); }
        function onAiChanged() { root.refresh(); }
    }
}
