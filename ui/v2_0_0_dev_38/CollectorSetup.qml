// Builds the device collector and installs it as a system service; the system itself asks for the password.
// Depends on cargo, pkexec and the plugin's collector folder.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common

Item {
    id: root
    visible: false
    property var controller: null
    property string message: ""
    property bool fault: false
    readonly property bool busy: build.running || install.running
    readonly property string folder: decodeURIComponent(Qt.resolvedUrl("../../collector/").toString().replace(/^file:\/\//, ""))
    function start() { if (busy) return; message = ""; fault = false; build.running = true; }
    function fail(text) { fault = true; message = text; }

    Process {
        id: build
        command: ["cargo", "build", "--release", "--locked", "--manifest-path", root.folder + "Cargo.toml"]
        stderr: StdioCollector {}
        onExited: code => { if (code === 0) install.running = true; else root.fail(I18n.trFor("wellbeingInsights", "It could not be built. Check that Rust is installed.")); }
    }
    Process {
        id: install
        command: ["pkexec", "sh", root.folder + "setup.sh", "install", Quickshell.env("USER"), root.folder + "target/release/digital-activity-collector"]
        stderr: StdioCollector {}
        onExited: code => {
            if (code !== 0) { root.fail(I18n.trFor("wellbeingInsights", "It was not installed. Try again and enter your password.")); return; }
            root.message = I18n.trFor("wellbeingInsights", "Installed. If nothing is recorded, sign out and in once.");
            root.controller?.retryKeyboard();
        }
    }
}
