// Contextual destinations use the native DMS navigation rail at both window sizes.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DNavigationBar {
    id: root
    property string section: "insights"
    property string area: "wellbeing"
    readonly property var sections: area === "devices" ? ["manageDevices", "keyboard", "pointing", "screens"]
        : area === "network" ? ["networkOverview", "networkInterfaces", "networkConnections", "networkHistory"]
        : area === "ai" ? ["aiOverview", "aiAgents", "aiModels", "aiAccounts"]
        : area === "settings" ? ["archive", "tracking"] : ["insights", "apps"]
    signal sectionRequested(string section)
    objectName: "digitalActivitySectionNavigation"
    orientation: Qt.Vertical
    evenlySpaced: false
    currentIndex: sections.indexOf(section)
    model: sections.map(section => ({
        insights: {icon: "query_stats", text: I18n.trFor("wellbeingInsights", "Insights")},
        apps: {icon: "apps", text: I18n.trFor("wellbeingInsights", "Apps")},
        manageDevices: {icon: "devices_other", text: I18n.trFor("wellbeingInsights", "Manage devices")},
        keyboard: {icon: "keyboard", text: I18n.trFor("wellbeingInsights", "Keyboard")},
        pointing: {icon: "mouse", text: I18n.trFor("wellbeingInsights", "Pointing Devices")},
        screens: {icon: "monitor", text: I18n.trFor("wellbeingInsights", "Screens")},
        networkOverview: {icon: "query_stats", text: I18n.trFor("wellbeingInsights", "Overview")},
        networkInterfaces: {icon: "settings_ethernet", text: I18n.trFor("wellbeingInsights", "Interfaces")},
        networkConnections: {icon: "wifi", text: I18n.trFor("wellbeingInsights", "Connections")},
        networkHistory: {icon: "history", text: I18n.trFor("wellbeingInsights", "History")},
        aiOverview: {icon: "query_stats", text: I18n.trFor("wellbeingInsights", "Overview")},
        aiAgents: {icon: "smart_toy", text: I18n.trFor("wellbeingInsights", "Agents")},
        aiModels: {icon: "neurology", text: I18n.trFor("wellbeingInsights", "Models")},
        aiAccounts: {icon: "manage_accounts", text: I18n.trFor("wellbeingInsights", "Manage accounts")},
        archive: {icon: "database", text: I18n.trFor("wellbeingInsights", "Archive")},
        tracking: {icon: "tune", text: I18n.trFor("wellbeingInsights", "Tracking & limits")}
    }[section]))
    onActivated: index => sectionRequested(sections[index])
}
