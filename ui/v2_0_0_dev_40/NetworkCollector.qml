// Owns the unprivileged Network companion and notifies active views after committed samples.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io

Item {
    id: root
    visible: false
    property bool enabledForPlugin: false
    property string clientPath
    property bool observing: false
    signal changed()

    onEnabledForPluginChanged: {
        if (enabledForPlugin) process.running = true;
        else {
            retry.stop();
            process.running = false;
        }
    }

    Timer {
        id: retry
        interval: 15000
        onTriggered: if (root.enabledForPlugin) process.running = true
    }

    Process {
        id: process
        command: ["python3", root.clientPath]
        stdout: SplitParser {
            onRead: line => {
                if (line !== "sample") return;
                root.observing = true;
                root.changed();
            }
        }
        onExited: {
            root.observing = false;
            root.changed();
            if (root.enabledForPlugin) retry.restart();
        }
    }
}
