import QtQuick
import Quickshell
import "core"
import "lock"

// Harness for tests/test-shell.sh: the lock screen of the Nothing theme (lock/LockNothing.qml) over the wallpaper.
// Three surfaces without a session lock: the main monitor with a wallpaper, another monitor without one, and a main
// monitor where someone types during the entrance. MONOLITH_TEST_STILL=1 turns the animations off.
// Prints "RESULT key=value" lines and quits.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    component Auth: QtObject {
        property string buffer: ""
        property bool fail: false
        property bool busy: false
        property bool leaving: false
        property string note: ""
        property int attempt: 0
        function submit() {}
    }
    function all(o, p) {
        let out = []
        for (const c of (o ? o.children || [] : [])) { if (c[p] !== undefined) out.push(c); out = out.concat(all(c, p)) }
        return out
    }
    readonly property bool still: Quickshell.env("MONOLITH_TEST_STILL") === "1"
    Auth { id: main } Auth { id: other } Auth { id: typing }
    FloatingWindow {
        implicitWidth: 1920; implicitHeight: 1080
        Loader { id: a; active: false; sourceComponent: LockContent { width: 1920; height: 1080; auth: main; primary: true; wallNote: Quickshell.env("HOME") + "/a.wall" } }
        Loader { id: b; active: false; sourceComponent: LockContent { width: 1920; height: 1080; auth: other; primary: false } }
        Loader { id: c; active: false; sourceComponent: LockContent { width: 1920; height: 1080; auth: typing; primary: true } }
    }
    function at(ms, f) { const t = Qt.createQmlObject("import QtQuick; Timer { running: true }", root); t.interval = ms; t.triggered.connect(f) }
    function skin(l) { return all(l.item, "wave")[0] }
    function shape(s) { return s ? [s.token, s.shut, s.key, s.wave, s.t, s.out].map(v => v.toFixed(2) * 1).join(",") : "none" }
    // how many LEDs of the padlock are lit
    function leds(l) { const p = all(l.item, "rows").filter(x => x.shut !== undefined)[0]; return p ? all(p, "lit").filter(x => x.lit).length : -1 }

    Timer {
        interval: 600; running: true
        onTriggered: {
            if (still) Config.animations = false
            a.active = b.active = c.active = true
            r("fields", [a, b].map(l => all(l.item, "echoMode").filter(x => x.visible).length).join(","))
            at(120, () => { all(c.item, "echoMode")[0].text = "ab" })
            at(500, () => { r("typed", typing.buffer + ":" + shape(skin(c))) })
            at(1800, () => {
                r("theme", Theme.nothing)
                r("open", shape(skin(a)))
                r("defocusIn", a.item.defocus)
                r("wall", [a, b].map(l => l.item.hasWall).join(","))
                r("dots", [a, b].map(l => all(l.item, "pitch").filter(x => x.visible && x.parent === l.item).length > 0).join(","))
                r("leds", leds(a))
                main.leaving = true
            })
            at(1800 + (still ? 60 : 700), () => { r("left", shape(skin(a))); r("defocusOut", a.item.defocus); Qt.quit() })
        }
    }
}
