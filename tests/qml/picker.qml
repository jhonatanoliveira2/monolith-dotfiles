import QtQuick
import Quickshell
import "core"
import "services"
import "settings"

// Harness for tests/test-shell.sh: the "Choose" button of the wallpaper folders and the profile picture, which share
// one file chooser (services/FilePicker.qml). zenity is a stub: it writes its arguments to ~/args and answers with
// ~/answer (an empty answer = cancelled); MONOLITH_TEST=none runs without any chooser.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    function entry(id) { return Registry.entries.find(e => e.id === id) }
    readonly property bool none: Quickshell.env("MONOLITH_TEST") === "none"
    SettingRow { id: row; entry: root.entry("wpStaticDir") }
    SettingRow { id: plain; entry: root.entry("kbLayout") || Registry.entries.find(e => e.type === "text" && !e.folder) }
    property var steps: none ? [
        () => row.browse(),
        () => { r("none", row.error !== "" && Settings.wpStaticDir === ""); Qt.quit() }
    ] : [
        () => { r("buttons", row.canBrowse + "/" + plain.canBrowse); row.browse() },
        () => { r("picked", Settings.wpStaticDir); row.browse() },
        () => { r("cancelled", Settings.wpStaticDir + "/" + row.error); Qt.quit() }
    ]
    property int at: 0
    Timer { interval: 900; running: true; repeat: true; onTriggered: root.steps[root.at++]() }
}
