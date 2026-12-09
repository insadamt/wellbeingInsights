// Preserved icon with live desktop fallback; depends on catalog file URLs and DMS icon lookup.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import qs.Modules.ControlCenter.Widgets

Item {
    id: root
    property var app: null
    property real iconSize: Theme.iconSizeLarge
    implicitWidth: iconSize
    implicitHeight: iconSize
    Image {
        id: archived
        anchors.fill: parent
        source: root.app?.icon ?? ""
        sourceSize: Qt.size(DCommon.Style.iconRasterSize(root.iconSize), DCommon.Style.iconRasterSize(root.iconSize))
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: false
        visible: status === Image.Ready
    }
    Loader {
        id: fallback
        anchors.fill: parent
        active: archived.source.toString() === "" || archived.status === Image.Error
        sourceComponent: CcAppIcon {
            appId: root.app?.source_ids?.[0] ?? root.app?.id ?? ""
            iconSize: root.iconSize
        }
    }
    DIcon { anchors.centerIn: parent; name: "apps"; size: root.iconSize; color: Theme.withAlpha(Theme.surfaceText, 0.62); visible: !fallback.active && archived.status !== Image.Ready }
}
