import QtQuick
import Quickshell
import "core"
import "lock"
import "services"
import "lock/panel.js" as P

// Harness for tests/test-shell.sh: the lock screen of the default theme (lock/LockPanel.qml) and its pure helpers
// (lock/panel.js). Three surfaces are built without a session lock: the main monitor, another monitor, and a main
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
    // every item below `o` that has the property `p`
    function all(o, p) {
        let out = []
        for (const c of (o ? o.children || [] : [])) { if (c[p] !== undefined) out.push(c); out = out.concat(all(c, p)) }
        return out
    }
    function helpers() {
        const n = (app, t, critical) => ({ id: t, app: app, icon: "", summary: "s" + t, body: "", critical: !!critical, time: t })
        r("group", P.group([n("A", 9), n("B", 8, true), n("A", 3)], 8).map(g => g.app + g.items.length + g.fresh + g.critical).join(","))
        r("groupNone", P.group(null, 0).length)
        r("line", [P.line({ summary: "Hi", body: "there" }), P.line({ summary: "Hi!", body: "there" }), P.line({ summary: "", body: "x" })].join("|"))
        const min = 60000
        r("agoPt", [0, 100 * min, 97 * min, 40 * min, -2800 * min].map(t => P.ago(t, 100 * min + 1, false)).join("|"))
        r("agoEn", [100 * min, 97 * min, 40 * min].map(t => P.ago(t, 100 * min + 1, true)).join("|"))
        r("rate", [P.rate(0, true), P.rate(999, true), P.rate(1500, false), P.rate(1500, true), P.rate(20 * 1024, true), P.rate(-5, true)].join("|"))
        r("level", [P.netLevel(0), P.netLevel(1e12), P.netLevel(NaN)].map(v => v.toFixed(2)).join("|"))
        const dev = "Inter-|   Receive\n face |bytes\n    lo: 500 0 0 0 0 0 0 0 500 0\nenp7s0: 100 1 0 0 0 0 0 0 40 1\nwlan0: 10 1 0 0 0 0 0 0 4 1\ndocker0: 900 0 0 0 0 0 0 0 900 0\n"
        const t = P.netTotals(dev); r("net", t.rx + "/" + t.tx)
        const day = Array.from({ length: 24 }, (_, i) => ({ hour: ("0" + (i + 10) % 24).slice(-2) }))
        const at = new Date(2026, 11, 8, 10, 20).getTime()
        r("hours", P.nextHours(day, at, new Date(2026, 11, 8, 13, 5).getTime(), 4).map(h => h.hour).join(","))
        r("forecast", [["00", true], ["15", true], ["00", false], ["12", false], ["15", false]].map(x => P.hourLabel(x[0], x[1])).join("|"))
        r("units", [P.gib(1073741824 * 1.5, true), P.gib(1073741824 * 1.5, false), P.mmss(65), P.mmss(3725), P.mmss(-1)].join("|"))
        r("icons", ["firefox", "/a/b.png", "http://x/y.png", "image://x", "../x", ""].map(P.iconName).join("|"))
        r("paths", ["/a/b.png", "file:///a/b%20c.png", "file:///a%0Ab", "file:///%ZZ", "http://x/y.png", "firefox", ""].map(P.localPath).join("|"))
        r("inside", [["/usr/share/a.png", "/usr/share"], ["/usr/shared/a.png", "/usr/share"], ["/usr/share", "/usr/share"], ["/a", ""]].map(x => P.inside(x[0], [x[1]])).join("|"))
        r("fileUrl", P.fileUrl("/a/b c#1?.png"))
        r("plain", Notifs.plain("<b>a</b> 1 < 2 &amp;&lt;i&gt;<br/>c").replace("\n", "/"))
        const icon = o => Notifs.iconOf(Object.assign({ image: "", appIcon: "", desktopEntry: "" }, o))
        r("iconOf", [icon({ appIcon: "x" }), icon({ image: "image://icon/y?z" }), icon({ image: "/c.png" }), icon({ image: "image://pixels/1", desktopEntry: "d" })].join("|"))
        r("list", Array.isArray(JSON.parse(Notifs.snapshot())))
    }
    readonly property bool still: Quickshell.env("MONOLITH_TEST_STILL") === "1"

    // files a notification or a player may name (made by the test under HOME); each one alone, then as candidates
    readonly property string files: Quickshell.env("HOME") + "/.cache/t/"
    SafeFile { id: fGood; paths: [root.files + "good #1.png"] }
    SafeFile { id: fPipe; paths: [root.files + "pipe"] }
    SafeFile { id: fOut; paths: ["/etc/passwd"] }
    SafeFile { id: fLink; paths: [root.files + "link"] }
    SafeFile { id: fLines; paths: [root.files + "lines"] }
    SafeFile { id: fNone; paths: [] }
    SafeFile { id: fSecond; paths: ["/etc/passwd", root.files + "good #1.png"] }

    Auth { id: main } Auth { id: other } Auth { id: typing }
    FloatingWindow {
        implicitWidth: 1920; implicitHeight: 1080
        Loader { id: a; active: false; sourceComponent: LockContent { width: 1920; height: 1080; auth: main; primary: true } }
        Loader { id: b; active: false; sourceComponent: LockContent { width: 1920; height: 1080; auth: other; primary: false } }
        Loader { id: c; active: false; sourceComponent: LockContent { width: 1920; height: 1080; auth: typing; primary: true } }
    }
    function at(ms, f) { const t = Qt.createQmlObject("import QtQuick; Timer { running: true }", root); t.interval = ms; t.triggered.connect(f) }
    readonly property var skin: all(a.item, "grow")[0]
    function shape(s) { return s ? [s.token, s.shut, s.key, s.grow, s.tWho, s.tPass, s.tLeft, s.tRight, s.out].map(v => v.toFixed(2) * 1).join(",") : "none" }

    Timer {
        interval: 600; running: true       // the settings are in
        onTriggered: {
            helpers()
            if (still) Config.animations = false
            a.active = b.active = c.active = true
            r("skins", [a, b].map(l => all(l.item, "grow").length + "/" + all(l.item, "echoMode").length).join(","))
            at(120, () => { all(c.item, "echoMode")[0].text = "ab" })
            at(500, () => { r("typed", typing.buffer + ":" + shape(all(c.item, "grow")[0])) })
            at(2400, () => {
                r("open", shape(skin))
                r("files", [fGood, fPipe, fOut, fLink, fLines, fNone, fSecond].map(f => f.url.replace(root.files, "~")).join("|"))
                const n = all(a.item, "groups")[0], pills = all(n, "maxText").filter(x => x.visible)
                r("notifs", n.groups.map(g => g.app + ":" + g.items[0].body).join(",") + "/" + all(n, "elide").filter(x => x.visible && x.opacity > 0).map(x => x.text).filter(t => /secret/.test(t)).length)
                r("notifsText", all(n, "elide").map(x => x.text).filter(t => /otific/.test(t)).join("|"))
                r("pills", pills.map(p => p.text + ":" + p.action).join(","))
                r("times", [0, 9, 12, 13].map(h => { a.item.now = new Date(2026, 0, 1, h, 5); return skin.clock }).join("|"))
                r("cards", all(a.item, "level").filter(x => x.surface !== undefined).length)
                r("tilt", all(a.item, "lean").every(x => x.lean === 0))
                r("clock", all(a.item, "maxText").filter(x => x.visible && x.text === skin.clock).length)
                Settings.lockNotifs = false; r("hidden", n.groups.length)
                const was = skin.tick; at(300, () => r("sway", skin.tick > was))
            })
            at(2800, () => { main.leaving = true })
            at(3800, () => { r("left", shape(skin)); r("defocus", a.item.defocus) })
            at(3900, () => Qt.quit())
        }
    }
}
