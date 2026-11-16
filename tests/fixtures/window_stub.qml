// Minimal preload target for daemon lifecycle checks; real window rendering is checked separately.
import QtQuick

Item {
    property string pluginId: ""
    property var pluginService: null
    property int opens: 0
    visible: false
    function showWindow() { opens++; visible = true; }
}
