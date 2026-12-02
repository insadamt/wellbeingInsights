// Exercises window-model events and lock/startup baselines without requiring a compositor.
import QtQuick
import QtTest
import "../ui/v2_0_0_dev_11" as UI

TestCase {
    id: test
    name: "ActivityTracker"
    property var events: []
    Component { id: toplevel; QtObject { property string appId: "" } }
    QtObject {
        id: testWindows
        property var values: []
        signal objectInsertedPost(var object, int index)
        signal objectRemovedPre(var object, int index)
    }
    Component {
        id: component
        UI.ActivityTracker {
            windows: testWindows
            ignoredAppIds: ["shell"]
            focusedWindow: null
            baselineDelay: 25
            onCounted: (metric, appId) => test.events.push([metric, appId])
        }
    }
    function insertWindow(appId) {
        const window = createTemporaryObject(toplevel, test, {appId});
        testWindows.values.push(window);
        testWindows.objectInsertedPost(window, testWindows.values.length - 1);
        return window;
    }
    function test_lifetimes_and_lock() {
        testWindows.values = [];
        events = [];
        const originalEditor = insertWindow("editor");
        const tracker = createTemporaryObject(component, test);
        tracker.focusedWindow = originalEditor;
        tracker.enabled = true;
        insertWindow("existing");
        tryCompare(tracker, "observing", true);
        compare(events, []);
        const editor = insertWindow("editor");
        testWindows.objectInsertedPost(editor, 2);
        const browser = insertWindow("");
        const shell = insertWindow("shell");
        browser.appId = "browser";
        browser.appId = "browser-changed";
        const unlabelled = insertWindow("");
        testWindows.objectRemovedPre(unlabelled, testWindows.values.indexOf(unlabelled));
        unlabelled.appId = "too-late";
        tracker.focusedWindow = null;
        tracker.focusedWindow = shell;
        tracker.focusedWindow = editor;
        browser.appId = "browser";
        tracker.focusedWindow = browser;
        browser.appId = "browser-new-class";
        tracker.focusedWindow = originalEditor;
        compare(events, [["openings", "editor"], ["openings", "browser"], ["switches", "browser"], ["switches", "editor"]]);

        tracker.enabled = false;
        tracker.focusedWindow = insertWindow("locked-window");
        tracker.enabled = true;
        tracker.focusedWindow = browser;
        tryCompare(tracker, "armed", true);
        compare(events.length, 4);
        tracker.focusedWindow = originalEditor;
        insertWindow("editor");
        compare(events.slice(4), [["switches", "editor"], ["openings", "editor"]]);
        tracker.enabled = false;
    }
}
