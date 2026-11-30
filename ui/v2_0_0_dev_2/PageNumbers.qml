// Bounded page-number navigation; depends on DMS buttons and a zero-based page offset.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Flow {
    id: root
    property int total: 0
    property int pageSize: 50
    property int offset: 0
    property bool busy: false
    readonly property int pageCount: Math.ceil(total / pageSize)
    readonly property int currentPage: Math.floor(offset / pageSize) + 1
    signal pageRequested(int page)
    spacing: Theme.spacingXS
    visible: pageCount > 1
    function pages() {
        const values = [1, currentPage - 1, currentPage, currentPage + 1, pageCount]
            .filter((value, index, all) => value >= 1 && value <= pageCount && all.indexOf(value) === index)
            .sort((a, b) => a - b);
        const result = [];
        for (let i = 0; i < values.length; i++) {
            if (i && values[i] - values[i - 1] > 1) result.push(0);
            result.push(values[i]);
        }
        return result;
    }
    DButton {
        iconName: I18n.isRtl ? "chevron_right" : "chevron_left"
        variant: "text"
        enabled: !root.busy && root.currentPage > 1
        Accessible.name: I18n.trFor("wellbeingInsights", "Previous page")
        onClicked: root.pageRequested(root.currentPage - 1)
    }
    Repeater {
        model: root.pages()
        DButton {
            required property int modelData
            text: modelData ? String(modelData) : "…"
            variant: modelData === root.currentPage ? "tonal" : "text"
            enabled: modelData > 0 && !root.busy
            Accessible.name: modelData ? I18n.trFor("wellbeingInsights", "Page %1").arg(modelData) : ""
            Accessible.selected: modelData === root.currentPage
            onClicked: root.pageRequested(modelData)
        }
    }
    DButton {
        iconName: I18n.isRtl ? "chevron_left" : "chevron_right"
        variant: "text"
        enabled: !root.busy && root.currentPage < root.pageCount
        Accessible.name: I18n.trFor("wellbeingInsights", "Next page")
        onClicked: root.pageRequested(root.currentPage + 1)
    }
}
