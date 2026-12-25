import QtQuick
import Quickshell
import Quickshell.Io

// A long-running command whose output lines are events (`ip monitor`, `gdbus monitor`...): each line emits
// `event`. It runs while `wanted`; if it exits on its own it is logged with its error output and started
// again after a pause, so a backend that restarts does not leave the shell without updates. The pause doubles with
// each failure in a row (5 s to a minute): a program that cannot work here is not started 700 times an hour.
Process {
    id: w
    property string label: ""
    property bool wanted: false
    property bool waiting: false              // it died: not running until the pause is over
    property int pause: 5000                  // ms before the first retry
    property int fails: 0                     // in a row; one that ran for a minute had worked
    property double began: 0
    signal event()
    function pauseAfter(n) { return Math.min(12 * pause, pause * Math.pow(2, Math.max(0, n - 1))) }
    function failsAfter(n, ranMs) { return ranMs >= 60000 ? 1 : n + 1 }
    onStarted: began = Date.now()
    // asked for again (a page opened): at once, whatever pause the last failures had reached
    onWantedChanged: { fails = 0; retryTimer.stop(); waiting = false }
    running: wanted && !waiting
    stdout: SplitParser { onRead: w.event() }
    // the last lines of the error output only: these commands run for the whole session
    property var errTail: []
    stderr: SplitParser { onRead: l => { if (l.trim()) w.errTail = w.errTail.concat([l.trim()]).slice(-5) } }
    onExited: code => {
        if (!w.wanted) return
        console.warn("[events]", w.label, "exited", code, w.errTail.join(" | "))
        w.errTail = []
        w.fails = w.failsAfter(w.fails, Date.now() - w.began)
        w.waiting = true
        retryTimer.interval = w.pauseAfter(w.fails)
        retryTimer.restart()
    }
    // Process takes no child objects: the retry timer hangs off a property. It never writes `running`: that would
    // replace the binding above, and the command would go on after nobody wants it.
    property Timer retry: Timer { id: retryTimer; onTriggered: w.waiting = false }
}
