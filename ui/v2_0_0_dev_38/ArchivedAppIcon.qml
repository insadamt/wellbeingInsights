// Preserved icon with live desktop fallback, on a plate when the theme would swallow it; depends on catalog file URLs,
// DMS icon lookup and IconContrast.js.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Common as DCommon
import qs.DCommon.Widgets
import qs.Modules.ControlCenter.Widgets
import "IconContrast.js" as IconContrast

Item {
    id: root
    property var app: null
    property real iconSize: Theme.iconSizeLarge
    implicitWidth: iconSize
    implicitHeight: iconSize
    readonly property string appId: app?.source_ids?.[0] ?? app?.id ?? ""
    // A web app's icon is a plain file behind the desktop lookup; themed icons have no path here and need no plate.
    readonly property string desktopFile: {
        if (!fallback.active || !appId) return "";
        const path = Paths.getAppIcon(appId, DesktopEntries.heuristicLookup(appId)).match(/^(?:file:\/\/|image:\/\/icon\/)?(\/[^?]+)/);
        return path ? "file://" + path[1] : "";
    }
    readonly property string file: fallback.active ? desktopFile : archived.source.toString()
    property var tones: null
    readonly property bool plated: IconContrast.vanishes(tones, Theme.surfaceContainer)
    onFileChanged: recallTones()
    function recallTones() { tones = IconContrast.recall(file); }
    // Later, because knowing the tones unloads the reader that is still reporting them.
    function learn(source, colors) { if (IconContrast.remember(source, colors)) Qt.callLater(recallTones); }
    Loader {
        active: root.file !== "" && root.tones === null
        sourceComponent: ColorQuantizer {
            source: root.file
            depth: 2
            rescaleSize: 32
            onColorsChanged: root.learn(source.toString(), colors)
        }
    }
    Rectangle {
        objectName: "digitalActivityIconPlate"
        anchors.fill: parent
        radius: width * 0.24
        color: Theme.withAlpha(Theme.surfaceText, 0.78)
        visible: root.plated
    }
    Image {
        id: archived
        anchors.fill: parent
        anchors.margins: root.plated ? root.iconSize * 0.12 : 0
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
        anchors.margins: archived.anchors.margins
        active: archived.source.toString() === "" || archived.status === Image.Error
        sourceComponent: CcAppIcon {
            appId: root.appId
            iconSize: root.iconSize
        }
    }
    DIcon { anchors.centerIn: parent; name: "apps"; size: root.iconSize; color: Theme.withAlpha(Theme.surfaceText, 0.62); visible: !fallback.active && archived.status !== Image.Ready }
}
