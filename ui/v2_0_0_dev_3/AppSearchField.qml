// Shared app-search input for Insights and the catalog. Depends on DMS field layout and focus behavior.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

DTextField {
    labelText: I18n.trFor("wellbeingInsights", "Search apps")
    expressive: true
    controlHeight: Math.max(44, Theme.buttonHeightM)
    backgroundColor: Theme.surfaceContainerHigh
    normalBorderColor: Theme.outline
    borderWidth: Math.max(1, Theme.outlineWidth)
    leftIconName: "search"
    showClearButton: true

    function focusSearch() {
        forceActiveFocus();
        selectAll();
    }
}
