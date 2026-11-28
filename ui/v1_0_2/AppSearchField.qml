// Shared app-search input for Insights and the catalog. Depends on DMS field layout and focus behavior.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DTextField {
    labelText: I18n.trFor("wellbeingInsights", "Search apps")
    leftIconName: "search"
    outlined: true
    showClearButton: true

    function focusSearch() {
        forceActiveFocus();
        selectAll();
    }
}
