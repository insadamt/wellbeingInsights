// Synthetic source snapshots for testing the real QML-to-Python archive bridge.
pragma Singleton
import QtQuick

QtObject {
    property int active: 600
    property int previousActive: -1
    property var clock: () => new Date()
    property int summaryCount: 0
    property bool holdResponse: false
    property var heldReply: null

    function sendRequest(method, params, callback) {
        if (method !== "wellbeing.summary" || params.days !== 92)
            throw new Error("Unexpected DMS request");
        summaryCount++;
        const now = clock();
        const yesterday = new Date(now.getTime());
        yesterday.setDate(yesterday.getDate() - 1);
        const row = (date, total) => ({date: Qt.formatDateTime(date, "yyyy-MM-dd"),
                                       active: total, apps: {editor: total}});
        const days = [row(now, active)];
        if (previousActive >= 0) days.unshift(row(yesterday, previousActive));
        const reply = () => callback({result: {days: days}});
        if (holdResponse) heldReply = reply;
        else reply();
    }
}
