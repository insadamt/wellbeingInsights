// Contract between the shell and a page. The shell owns the period, the header and the toolbar; a page only
// describes what they should show and draws its content, so nothing above the content moves between pages.
import QtQuick

Item {
    property string pluginId: "wellbeingInsights"
    property var controller: null
    property bool live: false
    property var selection: ({kind: "day", anchor: ""})
    property string today: ""
    property int firstDay: 1
    // ===== Header =====
    property string title: ""
    // Non-empty while a nested view is open; the header then shows a Back button with this label.
    property string backLabel: ""
    property Component mark: null
    property Component actions: null
    // ===== Toolbar =====
    property bool usesPeriod: true
    property Component filters: null
    // Takes the place of the period on pages without one, such as a choice of views.
    property Component views: null
    signal selectionRequested(var selection)
    signal pageRequested(string page)
    function goBack() {}
    // Returns true when the page used the key.
    function handleEscape() {
        if (backLabel === "") return false;
        goBack();
        return true;
    }
    function focusSearch() { return false; }
    function resetForOpening() {}
}
