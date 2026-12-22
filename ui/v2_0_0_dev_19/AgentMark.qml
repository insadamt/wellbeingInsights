// Mark of an AI agent: its bundled logo, or a generic icon for one without a logo.
import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "AiFormat.js" as Ai

Item {
    id: root
    property string agent: ""
    property real size: Theme.iconSizeMedium
    readonly property string logo: Ai.agentLogo(agent)
    implicitWidth: size
    implicitHeight: size
    Image { anchors.fill: parent; visible: root.logo !== ""; source: root.logo; sourceSize: Qt.size(Math.ceil(root.size * 2), Math.ceil(root.size * 2)); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true }
    DIcon { anchors.centerIn: parent; visible: root.logo === ""; name: Ai.agentIcon(root.agent); size: root.size; color: Theme.surfaceText }
}
