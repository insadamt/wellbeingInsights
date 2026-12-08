// Publish matching reports in place without fading the workspace; depends on token guards in the owning view.
import QtQuick

Item {
    id: root
    property var incoming: null
    readonly property var displayed: incoming
    property bool live: false
    property bool immediate: false
    readonly property real contentOpacity: 1
}
