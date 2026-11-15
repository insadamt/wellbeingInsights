// Translation contract for the isolated daemon integration test.
pragma Singleton
import QtQuick
QtObject {
    function trFor(pluginId, text) { return text; }
}
