// Tracking availability contract; no live DMS singleton is loaded by the test.
pragma Singleton
import QtQuick
QtObject {
    property bool available: true
    property bool tracking: true
}
