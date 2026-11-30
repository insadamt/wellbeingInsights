// Counts window lifetimes and focus transitions from a Quickshell ObjectModel and the host's session state.
import QtQml

QtObject {
    id: root
    required property var windows
    required property var focusedWindow
    readonly property string focusedAppId: focusedWindow?.appId ?? ""
    required property var ignoredAppIds
    property bool enabled: false
    property bool armed: false
    property bool windowApiSeen: false
    property int baselineDelay: 400
    property string lastFocusedApp: ""
    property var lastFocusedWindow: null
    property var observedWindows: new Map()
    readonly property bool observing: armed && windowApiSeen
    signal counted(string metric, string appId)

    function isApplication(appId) {
        return !!appId?.trim() && appId.length <= 4096 && !ignoredAppIds.includes(appId);
    }

    function identify(window, eligible) {
        const appId = window.appId;
        if (!appId?.trim()) return false;
        windowApiSeen = true;
        if (eligible && observing && isApplication(appId)) counted("openings", appId);
        return true;
    }

    function watch(window, eligible) {
        if (!window || observedWindows.has(window)) return;
        if (identify(window, eligible)) {
            observedWindows.set(window, null);
            return;
        }
        // Some compositors publish the application ID after the window appears.
        const readInitialAppId = () => {
            if (identify(window, eligible)) {
                stopWatching(window);
                observedWindows.set(window, null);
            }
        };
        observedWindows.set(window, readInitialAppId);
        window.appIdChanged.connect(readInitialAppId);
    }

    function stopWatching(window) {
        if (!observedWindows.has(window)) return;
        const pending = observedWindows.get(window);
        if (pending && window) window.appIdChanged.disconnect(pending);
        observedWindows.delete(window);
    }

    onEnabledChanged: {
        armed = false;
        lastFocusedApp = "";
        lastFocusedWindow = null;
        if (enabled) {
            for (const window of windows?.values ?? []) watch(window, false);
            baseline.restart();
        } else {
            baseline.stop();
            for (const window of observedWindows.keys()) stopWatching(window);
        }
    }

    onObservingChanged: if (observing) trackFocus()
    onFocusedWindowChanged: trackFocus()
    onFocusedAppIdChanged: trackFocus()

    function trackFocus() {
        if (!armed && enabled) baseline.restart();
        const appId = focusedWindow?.appId ?? "";
        if (!observing || !isApplication(appId)) return;
        if (lastFocusedWindow !== focusedWindow && lastFocusedApp && lastFocusedApp !== appId)
            counted("switches", appId);
        lastFocusedWindow = focusedWindow;
        lastFocusedApp = appId;
    }

    // Initial enumeration and the focus restored by unlocking establish a baseline.
    property Timer baseline: Timer {
        interval: root.baselineDelay
        onTriggered: {
            root.lastFocusedApp = root.isApplication(root.focusedAppId) ? root.focusedAppId : "";
            root.lastFocusedWindow = root.lastFocusedApp ? root.focusedWindow : null;
            root.armed = true;
        }
    }

    property Connections windowEvents: Connections {
        target: root.windows
        enabled: root.enabled
        function onObjectInsertedPost(window, index) {
            root.watch(window, root.armed);
            if (!root.armed) root.baseline.restart();
        }
        function onObjectRemovedPre(window, index) { root.stopWatching(window); }
    }

    Component.onDestruction: {
        for (const window of observedWindows.keys()) stopWatching(window);
    }
}
