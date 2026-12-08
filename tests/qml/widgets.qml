import QtQuick
import Quickshell
import "core"
import "services"
import "widgets/model.js" as Model

// Harness for tests/test-shell.sh: the desktop widget model (widgets/model.js: presets, free size within the
// limits, shapes, breakpoints, options, radius) and the migration of saved widgets by services/Widgets.qml. The
// test writes a settings.json with widgets of the old format (size 0..2) before the shell starts.
// Prints "RESULT key=value" and quits.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    function wh(d) { return d.w + "x" + d.h }

    Component.onCompleted: {
        // ── pure model ──
        const clock = Widgets.type("clock"), media = Widgets.type("media"), lyrics = Widgets.type("lyrics")
        // the presets give the old sizes exactly (320 wide, the type's height, x 0.8 / 1 / 1.3 on an 8 px grid)
        r("presetClock", [0, 1, 2].map(i => wh(Model.presetSize(clock, i))).join(","))
        r("presetMedia", [0, 1, 2].map(i => wh(Model.presetSize(media, i))).join(","))
        r("presetLyrics", [0, 1, 2].map(i => wh(Model.presetSize(lyrics, i))).join(","))
        // ... and the content is drawn at exactly 0.8 / 1 / 1.3, all "normal"
        r("presetK", [0, 1, 2].map(i => { const p = Model.presetSize(clock, i); return Model.scale(clock, p.w, p.h) }).join(","))
        r("presetLayout", Widgets.types.map(t => [0, 1, 2].map(i => { const p = Model.presetSize(t, i); return Model.layout(t, p.w, p.h) }).join("/")).join(","))
        // every preset is within the type's limits (fit changes nothing)
        r("presetFits", Widgets.types.every(t => [0, 1, 2].every(i => { const p = Model.presetSize(t, i); return wh(Model.fit(t, t.shapes[0], p.w, p.h)) === wh(p) })))
        // free size: clamped to the type's limits; circle / square 1:1; pill at least 1.5:1
        r("fitMin", wh(Model.fit(clock, "rect", 10, 10)))
        r("fitMax", wh(Model.fit(clock, "rect", 5000, 5000)))
        r("fitCircle", wh(Model.fit(clock, "circle", 300, 120)))
        r("fitPill", wh(Model.fit(clock, "pill", 200, 160)))
        r("keepRatio", wh(Model.keepRatio(400, 10, 2.5)))
        // breakpoints
        r("minCompact", Widgets.types.map(t => t.id + ":" + Model.layout(t, t.min.w, t.min.h)).join(","))
        r("layouts", [Model.layout(clock, 200, 88), Model.layout(clock, 320, 128), Model.layout(clock, 600, 260)].join(","))
        // shapes a type does not declare fall back to its first
        r("shapeFallback", Model.shapeFor(Widgets.type("system"), "circle") + "," + Model.shapeFor(clock, "pill"))
        // radius: circle / pill from the size, rect from the instance or the theme
        r("radius", [Model.radius({ shape: "circle", w: 200, h: 200 }, 16), Model.radius({ shape: "pill", w: 300, h: 100 }, 16),
                     Model.radius({ shape: "rect", w: 300, h: 100, radius: null }, 16), Model.radius({ shape: "rect", w: 300, h: 100, radius: 4 }, 16)].join(","))
        // normalize: defaults filled, unknown fields kept, `size` dropped, bad values fixed (clock has no circle)
        const n = Model.normalize({ uid: "a", type: "clock", size: 2, x: -5, y: 12.4, style: "neon", opacity: 3, shape: "circle", options: { seconds: false }, extra: 7 }, clock)
        r("normalize", [wh(n), n.x, n.y, n.shape, n.style, n.opacity, String(n.radius), n.options.seconds, n.options.date, n.extra, n.size === undefined, n.z, n.locked].join(","))
        r("nextZ", Model.nextZ([{ z: 2 }, { z: 5 }, {}]))
        // migrate: unknown types kept as they are, a second run changes nothing
        const legacy = [{ uid: "u1", type: "clock", size: 0, x: 8, y: 8 }, { uid: "u2", type: "gone", size: 1, keep: true }]
        const m1 = Model.migrate(legacy, Widgets.type)
        const m2 = Model.migrate(m1.list, Widgets.type)
        r("migrateOnce", m1.changed + "," + m2.changed + "," + wh(m1.list[0]) + "," + JSON.stringify(m1.list[1]))
        // Widgets.dims of a type, of a preset, of a placed widget
        const d = Widgets.dims({ type: "media", w: 480, h: 160 })
        r("dims", wh(Widgets.dims(clock)) + "," + wh(Widgets.dims(clock, 2)) + "," + wh(d) + "," + d.k + "," + d.layout)
        r("sizeOf", Widgets.sizeOf({ type: "clock", w: 256, h: 104 }) + "," + Widgets.sizeOf({ type: "clock", w: 300, h: 120 }))
        wait.start()
    }

    // the saved widgets, once Settings has read the file and Widgets migrated it
    Timer {
        id: wait
        interval: 100; repeat: true
        property int n: 0
        onTriggered: {
            const ws = Settings.widgets || []
            if (Settings.loaded && !ws.some(w => w && w.size !== undefined && Widgets.type(w.type)) || ++n > 60) {
                stop()
                root.r("saved", ws.map(w => w.uid + ":" + (w.w !== undefined ? root.wh(w) : "-") + ":" + (w.shape || "-") + ":" + (w.style || "-")).join(","))
                const u3 = ws.find(w => w.uid === "u3")
                root.r("savedKept", u3 ? u3.custom + "," + u3.x + "," + u3.y + "," + u3.workspace + "," + JSON.stringify(u3.options) : "missing")
                root.r("savedUnknown", JSON.stringify(ws.find(w => w.uid === "u9") || null))
                // live changes: free size clamped, a field, an option, a preset
                Widgets.setSize("u1", 5000, 40)
                Widgets.set("u2", "shape", "circle")
                Widgets.setOption("u3", "progress", false)
                Widgets.resize("u4", 0)
                after.start()
            }
        }
    }
    Timer {
        id: after
        interval: 200
        onTriggered: {
            const ws = Settings.widgets || []
            const g = uid => ws.find(w => w.uid === uid) || {}
            root.r("setSize", root.wh(g("u1")))
            root.r("setShape", g("u2").shape + "," + root.wh(g("u2")))
            root.r("setOption", (g("u3").options || {}).progress + "," + (g("u3").options || {}).cover)
            root.r("resize", root.wh(g("u4")) + "," + Widgets.sizeOf(g("u4")))
            quit.start()        // Settings writes the file after a short pause
        }
    }
    Timer { id: quit; interval: 1500; onTriggered: Qt.quit() }
}
