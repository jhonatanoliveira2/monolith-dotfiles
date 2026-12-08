import QtQuick
import Quickshell
import "core"
import "services"
import "clip/clip.js" as Clip

// Harness for tests/test-shell.sh: the clipboard helpers (clip/clip.js: type detection, filters, times, merge,
// paste keys) and services/Clipboard.qml against tests/fake-cliphist.py (listing, the times file, pin, unpin,
// delete, wipe, thumbnails, full text). The fake's database is filled by the test before the shell starts.
// Prints "RESULT key=value" and quits.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    property var steps: []
    function then(ms, fn) { steps.push([ms, fn]) }
    function next() {
        const s = steps.shift()
        if (!s) { Qt.quit(); return }
        stepTimer.fn = s[1]; stepTimer.interval = s[0]; stepTimer.restart()
    }
    Timer { id: stepTimer; property var fn: null; onTriggered: { fn(); root.next() } }

    Component.onCompleted: {
        // ── clip.js ──
        const k = p => Clip.kind(p)
        r("kinds", [k("[[ binary data 21 KiB png 800x240 ]]"), k("[[ binary data 3 KiB ]]"), k("file:///home/u/a.txt file:///home/u/b.txt"),
                    k("~/Documents/x.pdf"), k("#D71921"), k("rgb(215, 25, 33)"), k("https://quickshell.org"), k("www.example.com/x"),
                    k("git clone https://github.com/x/y"), k("const a = f(b);"), k("hello, world; how are you"),
                    k("black · white dots · one red"), k("hyprctl eval 'hl.config({})'"), k("if (a && b) { go() }")].join(","))
        r("colors", [Clip.colorOf("#abc"), Clip.colorOf("#D71921"), Clip.colorOf("#11223380"), Clip.colorOf("rgba(255,0,0,0.5)"),
                     Clip.colorOf("rgb(300,0,0)"), Clip.colorOf("#ggg")].join(","))
        r("image", JSON.stringify(Clip.imageInfo("[[ binary data 1.5 MiB jpeg 1920x1080 ]]")))
        r("parse", JSON.stringify(Clip.parseList("12\thello\n\nbad line\n7\ta\tb\n")))
        const es = [{ preview: "https://a.org", kind: "link" }, { preview: "note", kind: "text", pinned: true },
                    { preview: "[[ binary data 1 KiB png 2x2 ]]", kind: "image" }, { preview: "Hello World", kind: "text" }]
        const f = (flt, q) => es.filter(e => Clip.matches(e, flt, q)).map(e => e.preview.slice(0, 5)).join("|")
        r("filters", [f("all", ""), f("text", ""), f("links", ""), f("images", ""), f("pinned", ""), f("all", "world hello"), f("all", "LINK")].join(" / "))
        r("times", JSON.stringify(Clip.parseTimes("1000\t5\nx\t6\n2000\t5\n3000\t\n")))
        const now = 100 * 86400000
        r("ago", [Clip.ago(now - 5000, now, "en"), Clip.ago(now - 300000, now, "pt"), Clip.ago(now - 7200000, now, "en"),
                  Clip.ago(now - 3 * 86400000, now, "en"), Clip.ago(now - 21 * 86400000, now - 0, "pt"), Clip.ago(0, now, "en")].join(","))
        r("bytes", [Clip.bytes(12), Clip.bytes(1536), Clip.bytes(3 * 1048576)].join(","))
        r("paste", [Clip.pasteMods("com.mitchellh.ghostty", ""), Clip.pasteMods("kitty", ""), Clip.pasteMods("firefox", ""),
                    Clip.pasteMods("myterm", "/usr/bin/myterm -e"), Clip.pasteMods("", "ghostty")].join(","))
        const merged = Clip.merge([{ key: "k1", preview: "pinned text", kind: "text", time: 5 }, { key: "k2", preview: "two", time: 9 }],
                                  [{ id: "3", preview: "pinned text" }, { id: "2", preview: "fresh" }], { "2": 42 })
        r("merge", merged.map(e => e.key + ":" + e.pinned + ":" + e.time).join(","))
        r("meta", Clip.meta({ preview: "[[ binary data 21 KiB png 800x240 ]]", kind: "image", time: now - 120000 }, now, "en").join(" · "))
        r("list", JSON.stringify(Clip.list(" Foo, bar ,,BAZ ")))

        // ── the service, against the fake cliphist ──
        Clipboard.count
        then(1500, () => {
            r("available", Clipboard.available)
            r("svcCount", Clipboard.count)
            r("svcKinds", Clipboard.entries.map(e => e.kind).join(","))
            r("svcTime", Clipboard.entries.length ? Clipboard.entries[0].time : -1)
            const img = Clipboard.entries.find(e => e.kind === "image")
            Clipboard.thumb(img)
            Clipboard.fullText(Clipboard.entries.find(e => e.preview.startsWith("line one")), t => r("full", JSON.stringify(t)))
            Clipboard.togglePin(Clipboard.entries.find(e => e.preview === "keep me"))
        })
        then(1200, () => {
            const img = Clipboard.entries.find(e => e.kind === "image")
            r("thumb", Clipboard.thumbs[img.key] || "")
            // kept outside the thumbnails folder: the wipe below empties it
            if (Clipboard.thumbs[img.key]) Jobs.run("t", ["cp", Clipboard.thumbs[img.key], Quickshell.env("XDG_RUNTIME_DIR") + "/kept.png"])
            r("pinned", Clipboard.entries.filter(e => e.pinned).map(e => e.preview).join("|"))
            r("pinFirst", Clipboard.entries[0].pinned + ":" + Clipboard.entries[0].preview)
            r("dupHidden", Clipboard.entries.filter(e => e.preview === "keep me").length)
            Clipboard.remove(Clipboard.entries.find(e => e.preview === "https://quickshell.org"))
        })
        then(1200, () => {
            r("afterDelete", Clipboard.history.map(e => e.preview).join("|"))
            Clipboard.wipe()
        })
        then(1500, () => {
            r("afterWipe", Clipboard.history.length + ":" + Clipboard.entries.map(e => e.preview).join("|"))
            Clipboard.unpin(Clipboard.pins[0].key)
        })
        then(600, () => r("afterUnpin", Clipboard.pins.length + ":" + Clipboard.count))
        next()
    }
}
