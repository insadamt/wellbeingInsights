// Synthetic source snapshots for testing the real QML-to-Python archive bridge.
pragma Singleton
import QtQuick
QtObject {
    property int active: 600
    function sendRequest(method, params, callback) {
        callback({result: {days: [{date: Qt.formatDateTime(new Date(), "yyyy-MM-dd"), active: active, apps: {editor: active}}]}});
    }
}
