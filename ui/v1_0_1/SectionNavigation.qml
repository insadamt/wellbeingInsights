// Persistent DMS destinations; depends on the shared navigation bar for keyboard, theme and density behavior.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DNavigationBar {
    id: root
    property string section: "insights"
    property bool rail: false
    readonly property var sections: ["insights", "apps", "archive"]
    signal sectionRequested(string section)
    orientation: rail ? Qt.Vertical : Qt.Horizontal
    evenlySpaced: true
    currentIndex: Math.max(0, sections.indexOf(section))
    model: [
        {icon: "query_stats", text: I18n.trFor("wellbeingInsights", "Insights")},
        {icon: "apps", text: I18n.trFor("wellbeingInsights", "Apps")},
        {icon: "database", text: I18n.trFor("wellbeingInsights", "Archive")}
    ]
    onActivated: index => sectionRequested(sections[index])
}
