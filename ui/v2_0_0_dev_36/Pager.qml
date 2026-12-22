// Steps through a long list and says where in it you are.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Row {
    id: root
    property int page: 0
    property int pageSize: 30
    property int total: 0
    // Rows shown before the first page of the list itself; they count, but never turn a page.
    property int ahead: 0
    readonly property int pages: Math.max(1, Math.ceil(total / pageSize))
    signal requested(int page)
    visible: pages > 1
    spacing: Theme.spacingXS
    Caption {
        anchors.verticalCenter: parent.verticalCenter
        rightPadding: Theme.spacingS
        font.features: ({tnum: 1})
        text: I18n.trFor("wellbeingInsights", "%1 – %2 of %3").arg(root.page === 0 ? 1 : root.page * root.pageSize + root.ahead + 1).arg(Math.min(root.total, (root.page + 1) * root.pageSize) + root.ahead).arg(root.total + root.ahead)
    }
    DActionButton { objectName: "digitalActivityPagerBack"; iconName: I18n.isRtl ? "chevron_right" : "chevron_left"; iconColor: Theme.surfaceText; enabled: root.page > 0; Accessible.name: I18n.trFor("wellbeingInsights", "Previous page"); onClicked: root.requested(root.page - 1) }
    DActionButton { objectName: "digitalActivityPagerNext"; iconName: I18n.isRtl ? "chevron_left" : "chevron_right"; iconColor: Theme.surfaceText; enabled: root.page < root.pages - 1; Accessible.name: I18n.trFor("wellbeingInsights", "Next page"); onClicked: root.requested(root.page + 1) }
}
