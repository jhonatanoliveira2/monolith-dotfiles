import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "services"
import "settings"

// Harness for tests/test-shell.sh: what the shell does when a program it relies on fails or hangs. The programs are
// stubs: hyprctl refuses the 9999x9999 mode, grim never ends, pkexec is cancelled (126).
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    function mon(w) { return { name: "T-1", desc: "", width: w, height: 1080, refresh: 60, scale: 1, transform: 0, x: 0, y: 0, disabled: false, modes: [] } }
    function toasts() { return Notifs.internal.map(t => t.title).join("|") }
    property var steps: [
        // a refused layout goes back by itself, keeps the reason and is not saved
        () => { Displays.monitors = [mon(1920)]; Displays.apply([mon(9999)], "") },
        () => r("refused", Displays.pending + "/" + Displays.monitors[0].width + "/" + Displays.countdown + "/" + (Displays.error !== "")),
        // Keep pressed before the answer: still not saved
        () => { Displays.apply([mon(9999)], ""); Displays.keep() },
        () => r("keptTooSoon", Displays.pending + "/" + Displays.monitors[0].width + "/" + (Displays.error !== "")),
        () => { genFile("none"); Displays.apply([mon(1280)], "") },
        () => { r("accepted", Displays.pending + "/" + Displays.monitors[0].width + "/" + Displays.error); Displays.keep() },
        () => { r("kept", Displays.pending + "/" + Displays.error); genFile("kept") },
        // Revert pressed before the answer: the old layout is sent once the first command has ended
        () => { Displays.apply([mon(1600)], ""); Displays.revert() },
        () => r("reverted", Displays.pending + "/" + Displays.monitors[0].width),
        // the file cannot be written: said, not swallowed
        () => { Displays.file; swap.running = true },
        () => { Displays.apply([mon(1366)], "") },
        () => Displays.keep(),
        () => r("notWritten", Displays.error !== ""),
        // grim hangs: the next capture is possible again
        () => { Capture.screenName = "T-1"; Capture.grimTimeout = 1; Capture.busy = true; Capture.freezeNow() },
        () => {}, () => {}, () => {},
        () => { r("grim", Capture.busy + "/" + toasts()); Notifs.internal = [] },
        // the charge limit's password dialog is cancelled
        () => { Battery.setLimit(80) },
        () => r("limit", toasts()),
        // the plugin check fails: what was known stays, and the effects are not switched off
        () => {
            Settings.micNoise = true; Settings.micNoiseEngine = "rnnoise"
            r("detect", MicFx.detected("rnnoise\t/p/librnnoise.so\t\t\npm\tpacman\naur\t\ncc\t1\n") + "/" + MicFx.wanted)
            r("detectFailed", MicFx.detected("") + "/" + MicFx.wanted)
            r("detectCut", MicFx.detected("webrtc\t/p/x.so\t\t\n") + "/" + MicFx.wanted)
            r("detectGone", MicFx.detected("pm\tpacman\naur\t\ncc\t1\n") + "/" + MicFx.wanted)
            const e = Registry.entries.find(x => x.id === "lockMedia")
            r("lockMedia", e ? e.page + "/" + e.get() : "none")
            const n = Registry.entries.find(x => x.id === "lockNotifs")
            r("lockNotifs", n ? n.page + "/" + n.get() : "none")
        }
    ]
    function genFile(name) { shot.command = ["sh", "-c", 'f="$HOME/.config/hypr/generated/monitors.lua"; [ -f "$f" ] && w=$(grep -o "mode = \\"[0-9x]*" "$f") || w=absent; echo "RESULT file_$1=$w"', "sh", name]; shot.running = true }
    property int i: 0
    Timer {
        interval: 350; running: true; repeat: true
        onTriggered: { if (root.i >= root.steps.length) { Qt.quit(); return } root.steps[root.i++]() }
    }
    Proc { id: shot }
    Proc { id: swap; command: ["sh", "-c", 'd="$HOME/.config/hypr/generated"; rm -rf "$d/monitors.lua"; chmod 500 "$d"'] }
    component Proc: Process { stdout: SplitParser { onRead: l => console.log(l) } }
}
