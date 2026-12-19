import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "services"

// Harness for tests/test-shell.sh: the position of the media player, on fake players (tests/fake-mpris.py) living on
// the test's private bus. "ytm" has the two clocks of the YouTube Music app, with MONOLITH_TEST_BASE seconds between
// them; "other" is a well-behaved player.
ShellRoot {
    id: root
    readonly property string fake: Quickshell.env("MONOLITH_TEST_MPRIS")
    function say(k, v) { console.log("RESULT " + k + "=" + v) }
    // "ok" when the shell shows about `want` seconds of a track of `len` (the clocks run while the test does)
    function near(want, len) {
        const p = Media.position, live = Media.livePosition ? Media.livePosition() : Media.player.position   // the lyrics' clock
        return Math.abs(p - want) <= 1.6 && Math.abs(Media.length - len) < 0.5 && Math.abs(live - want) <= 1.6
            ? "ok" : Media.title + " " + p.toFixed(1) + "/" + Media.length + " live " + live.toFixed(1) + " want " + want.toFixed(1)
    }

    // the second on screen is the real one (changes within 0.35 s of it), not one behind
    function exact(key, real) {
        const shown = Math.floor(Media.position), off = Media.livePosition() - real
        say(key, Math.abs(off) <= 0.35 && shown >= Math.floor(real - 0.35) && shown <= Math.floor(real + 0.35)
            ? "ok" : "shown " + shown + " live " + Media.livePosition().toFixed(2) + " real " + real)
    }

    component App: Process {
        property string identity: ""
        property string base: "0"
        command: ["python3", root.fake, name, identity, base]
        property string name: ""
        property string asked: ""
        function exact(key) { asked = key; write("now\n") }
        stdout: SplitParser { onRead: line => root.exact(asked, Number(line)) }
        stdinEnabled: true
        running: true
        stderr: StdioCollector { onStreamFinished: if (text) console.log("fake-mpris:", text) }
    }
    App { id: ytm; name: "ytm"; identity: root.scene === "other" ? "Other" : "YouTube Music"; base: Quickshell.env("MONOLITH_TEST_BASE") }
    App { id: other; name: "other"; identity: "Other"; running: root.scene === "two" }
    // skip: skips in the app; stall: the sound stops with no signal, a track on repeat
    // one: a single player; two: another player takes over; late: the shell starts on a paused track
    readonly property string scene: Quickshell.env("MONOLITH_TEST_SCENE")

    property double t0: 0
    function at() { return (Date.now() - t0) / 1000 }       // seconds since the clock was last started
    property real clip: 0
    property real stopped: 0                                 // where the music was paused: measured, timers slip on a busy machine
    property int step: 0
    readonly property var steps: scene === "late" ? [
        [600, () => { ytm.write("track a 291 30\nplay\npause\n") }],
        [900, () => { Media.consumers++ }],
        [400, () => { root.say("latePaused", Media.length === 291 && Media.position <= 291 ? "ok" : Media.position + "/" + Media.length) }],
        [200, () => { ytm.write("play\n"); t0 = Date.now() }],
        [3000, () => root.say("lateHealed", near(30 + at(), 291))]
    ] : scene === "one" ? [
        [600, () => { Media.consumers++; ytm.write("track a 291 100.8\nplay\n"); t0 = Date.now() }],
        [3600, () => { root.say("playing", near(100.8 + at(), 291)); ytm.exact("exactPlaying") }],
        [650, () => ytm.exact("exactTick")],
        [100, () => { ytm.write("pause\n"); stopped = 100.8 + at() }],
        [500, () => { root.say("paused", near(stopped, 291)); ytm.exact("exactPaused") }],
        [10, () => Media.seekBy(60)],
        [600, () => root.say("seekPaused", near(stopped + 60, 291))],
        [10, () => { ytm.write("play\n"); t0 = Date.now() }],
        [400, () => { root.say("resumed", near(stopped + 60 + at(), 291)); ytm.exact("exactResumed") }],
        [2200, () => root.say("resumedLater", near(stopped + 60 + at(), 291))],
        [10, () => { Media.seekTo(20); t0 = Date.now() }],
        [400, () => root.say("seekPlaying", near(20 + at(), 291))],
        [10, () => { ytm.write("seek 200\n"); t0 = Date.now() }],
        [2800, () => root.say("appSeek", near(200 + at(), 291))],
        [10, () => { ytm.write("track b 200 0\n"); t0 = Date.now() }],
        [1600, () => root.say("nextTrack", near(at(), 200))]
    ] : scene === "skip" ? [
        [600, () => { Media.consumers++; ytm.write("track a 291 100\nplay\n") }],
        [3000, () => ytm.write("skip b 200 1.4 0\n")],                 // told late: the sound is 1.4 s ahead
        [2600, () => ytm.exact("skipFast")],                             // 1.2 s after the app told it
        [1000, () => ytm.exact("skipLate")],
        [100, () => ytm.write("skip c 180 0.3 2.5\n")],                 // told before the sound starts
        [1900, () => say("skipWaits", Media.title === "c" && Media.position < 0.5 ? "ok" : Media.title + " " + Media.position)],
        [3000, () => ytm.exact("skipLoaded")],
        [100, () => ytm.write("skip d 150 0.8 0.2\n")],                 // one after the other
        [300, () => ytm.write("skip e 160 0.8 0.2\n")],
        [300, () => ytm.write("skip f 170 0.8 0.2\n")],
        [3400, () => { say("skipTitle", Media.title === "f" && Media.length === 170 ? "ok" : Media.title + "/" + Media.length); ytm.exact("skipMany") }],
        [200, () => {}]
    ] : scene === "wrong" ? [   // the player gives a length that is too short: nothing to measure against
        [600, () => { Media.consumers++; ytm.write("track a 20 50\nplay\n") }],
        // tries end about 4, 8 and 24 s in; every 3 s it would be at 5 by now
        [26500, () => say("wrong", Media.misses === 3 && Media.position <= 21 ? "ok" : Media.misses + " misses, " + Media.position)]
    ] : scene === "other" ? [   // a well-behaved player past its length for a moment is not checked for good
        [600, () => { Media.consumers++; ytm.write("track a 20 17\nplay\n") }],
        [5200, () => { say("otherPast", Media.clocked && Media.position <= 21 ? "ok" : Media.clocked + " " + Media.position); ytm.write("track b 200 3\n") }],
        [2500, () => { say("otherFree", !Media.clocked && Media.drift === 0 ? "ok" : Media.clocked + " " + Media.drift); ytm.exact("otherAfter") }],
        [200, () => {}]
    ] : scene === "stall" ? [
        [600, () => { Media.consumers++; Media.verifyEvery = 2000; ytm.write("track a 291 100\nplay\n") }],
        [4000, () => ytm.write("stall 2.4\n")],
        [7400, () => ytm.exact("stall")],
        [100, () => ytm.write("track r 20 17\n")],
        [3000, () => ytm.write("silent 0\n")],
        [5000, () => ytm.exact("repeat")],
        [200, () => {}]
    ] : [   // another player takes over, and the music (paused meanwhile) comes back
        [600, () => { Media.consumers++; ytm.write("track a 291 200\nplay\n"); t0 = Date.now() }],
        [2800, () => root.say("music", near(200 + at(), 291))],
        [10, () => { ytm.write("pause\n"); stopped = 200 + at(); other.write("track clip 44 5\nplay\n"); t0 = Date.now() }],
        [1500, () => root.say("otherPlaying", near(5 + at(), 44))],
        [10, () => { other.write("seek 30\n"); t0 = Date.now() }],
        [1300, () => root.say("otherSeek", near(30 + at(), 44))],
        [10, () => { other.write("pause\n"); clip = 30 + at() }],
        [400, () => { Media.choose(Media.players.find(p => p.identity === "Other")); root.say("otherPaused", near(clip, 44)) }],
        [10, () => Media.choose(Media.players.find(p => p.identity === "YouTube Music"))],
        [300, () => root.say("back", near(stopped, 291))],
        [10, () => { ytm.write("play\npause\nplay\n") }],               // the measurement is stopped and wanted again at once
        [2600, () => ytm.exact("backPlays")],
        [200, () => {}]
    ]
    Timer {
        interval: root.step < root.steps.length ? root.steps[root.step][0] : 0
        running: true
        id: clock
        onTriggered: {
            root.steps[root.step][1]()
            if (++root.step < root.steps.length) clock.restart()
            else Qt.quit()
        }
    }
}
