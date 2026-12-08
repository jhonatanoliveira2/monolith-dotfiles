pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../core"
import "../clip/clip.js" as Clip

// Clipboard history (Super+V, clip/ClipboardMenu.qml). The history is cliphist's: hypr/scripts/clipboard.sh stores
// each copy (text and images, skipping sensitive copies, ignored apps and copies made while locked) and appends
// "<ms>\t<id>" to $XDG_STATE_HOME/monolith/clip-times. That file is watched (no polling): a change lists cliphist
// again. Pins are kept apart, as files in $XDG_DATA_HOME/monolith/clip-pins/ plus index.json, so they outlive
// cliphist's item limit and "clear history". Image thumbnails are decoded on demand into
// $XDG_RUNTIME_DIR/monolith-clip/thumbs (only for the rows on screen). Enter copies the entry and, with
// Settings.clipPaste, sends Ctrl+V (Ctrl+Shift+V in terminals) to the window that had the focus, through Hyprland's
// send_shortcut (no wtype / ydotool needed).
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/monolith"
    readonly property string timesPath: stateDir + "/clip-times"
    readonly property string pinsDir: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/monolith/clip-pins"
    readonly property string thumbsDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/monolith-clip/thumbs"

    property bool available: false          // cliphist found
    property bool checked: false
    property var history: []                // [{ id, preview }], newest first
    property var pins: []                   // [{ key, preview, kind, mime, time }]
    property var times: ({})                // { cliphist id: ms }
    readonly property var entries: Clip.merge(pins, history, times)
    readonly property int count: entries.length
    property real openedAt: 0               // for the opening time logged with MONOLITH_CLIP_DEBUG

    // singletons are created on first use: shell.qml calls this at startup, so the list is ready before the first Super+V
    function init() {}

    // ── startup: folders, the times file (watched), the pins ──
    Component.onCompleted: Jobs.run("clip", ["sh", "-c",
        'umask 077; mkdir -p "$1" "$2" "$3" && : >>"$4"; command -v cliphist >/dev/null && echo yes || echo no',
        "sh", stateDir, pinsDir, thumbsDir, timesPath], {}, (ok, out) => {
            root.available = out.trim() === "yes"
            root.checked = true
            timesFile.path = root.timesPath
            pinsFile.path = root.pinsDir + "/index.json"
        })

    FileView {
        id: timesFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.times = Clip.parseTimes(text()); refreshSoon.restart() }
    }
    FileView {
        id: pinsFile
        printErrors: false
        onLoaded: {
            try { const v = JSON.parse(text()); root.pins = Array.isArray(v) ? v.filter(p => p && p.key && p.preview !== undefined) : [] }
            catch (e) { root.pins = [] }
        }
    }
    function savePins() { pinsFile.setText(JSON.stringify(pins, null, 1) + "\n") }

    // ── the list: `cliphist list`, one at a time, again if asked meanwhile ──
    Timer { id: refreshSoon; interval: 60; onTriggered: root.refresh() }
    property bool listing: false
    property bool again: false
    function refresh() {
        if (!available) return
        if (listing) { again = true; return }
        listing = true
        Jobs.run("clip", ["cliphist", "list"], { timeout: 8000 }, (ok, out) => {
            listing = false
            if (ok) { history = Clip.parseList(out); pruneTimes() }
            if (again) { again = false; refresh() }
        })
    }
    // the times file only grows: keep the lines of entries still listed once it has many more
    function pruneTimes() {
        const ids = Object.keys(times)
        if (ids.length < history.length * 2 + 200) return
        const live = {}
        for (const e of history) live[e.id] = true
        timesFile.setText(ids.filter(id => live[id]).map(id => times[id] + "\t" + id).join("\n") + "\n")
    }

    // ── actions ──
    function open() { openedAt = Date.now(); if (available) refresh(); Popups.toggleOverlay("clipboard") }

    // copy an entry back to the clipboard; with paste (and Settings.clipPaste), paste it into the focused window
    function copy(e, paste) {
        if (!e) return
        const im = Clip.imageInfo(e.preview)
        const cmd = e.pinned
            ? ["sh", "-c", 'exec wl-copy --type "$2" <"$1"', "sh", pinsDir + "/" + e.pin, e.mime || "text/plain;charset=utf-8"]
            : im ? ["sh", "-c", 'cliphist decode "$1" | wl-copy --type "$2"', "sh", e.id, Clip.imageMime(im.fmt)]
                 : ["sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", e.id]
        Popups.closeOverlay()
        Jobs.run("clip", cmd, { timeout: 8000 }, ok => { if (ok && paste && Settings.clipPaste) pasteTimer.restart() })
    }
    // after the overlay let the keyboard go: Ctrl+V (Ctrl+Shift+V in a terminal) to the focused window
    Timer {
        id: pasteTimer
        interval: 160
        onTriggered: {
            const t = Hyprland.activeToplevel
            const cls = t ? String((t.wayland && t.wayland.appId) || (t.lastIpcObject && t.lastIpcObject.class) || "") : ""
            Hyprland.dispatch('hl.dsp.send_shortcut({ mods = "' + Clip.pasteMods(cls, Config.terminal) + '", key = "V" })')
        }
    }

    // delete an entry (a pinned one loses its pin and its copy)
    function remove(e) {
        if (!e) return
        if (e.pinned) { unpin(e.pin); return }
        history = history.filter(h => h.id !== e.id)
        Jobs.run("clip", ["sh", "-c", 'printf "%s\\t\\n" "$1" | cliphist delete; rm -f "$2/$1".*', "sh", e.id, thumbsDir], {}, () => refreshSoon.restart())
    }
    // clear the history (pins stay)
    function wipe() {
        history = []
        Jobs.run("clip", ["sh", "-c", 'cliphist wipe; rm -f "$1"/*', "sh", thumbsDir], {}, () => { timesFile.setText(""); refreshSoon.restart() })
    }

    function togglePin(e) {
        if (!e) return
        if (e.pinned) { unpin(e.pin); return }
        const key = Clip.pinKey(Date.now())
        const im = Clip.imageInfo(e.preview)
        const pin = { key: key, preview: e.preview, kind: e.kind, mime: im ? Clip.imageMime(im.fmt) : "text/plain;charset=utf-8", time: Date.now() }
        Jobs.run("clip", ["sh", "-c", 'umask 077; mkdir -p "$1" && cliphist decode "$2" >"$1/$3.part" && mv "$1/$3.part" "$1/$3"', "sh", pinsDir, e.id, key], {},
            ok => { if (ok) { root.pins = root.pins.concat([pin]); root.savePins() } })
    }
    function unpin(key) {
        pins = pins.filter(p => p.key !== key)
        savePins()
        Jobs.run("clip", ["rm", "-f", "--", pinsDir + "/" + key])
    }

    // ── on demand: image files (thumbnails) and the full text of the selected entry ──
    property var thumbs: ({})               // entry key -> file path, once decoded
    property var decoding: ({})
    function thumb(e) {
        if (!e) return ""
        if (e.pinned) return pinsDir + "/" + e.pin
        if (thumbs[e.key]) return thumbs[e.key]
        if (decoding[e.key]) return ""
        const im = Clip.imageInfo(e.preview)
        if (!im) return ""
        decoding[e.key] = true
        const f = thumbsDir + "/" + e.id + "." + im.fmt
        Jobs.run("clip", ["sh", "-c", '[ -s "$1" ] || { umask 077; mkdir -p "${1%/*}"; cliphist decode "$2" >"$1.$$" && mv "$1.$$" "$1"; }', "sh", f, e.id], {},
            ok => {
                const d = Object.assign({}, root.decoding); delete d[e.key]; root.decoding = d
                if (ok) { const t = Object.assign({}, root.thumbs); t[e.key] = f; root.thumbs = t }
            })
        return ""
    }
    // the first 4000 bytes of a text entry (the list only has cliphist's one-line preview)
    function fullText(e, done) {
        if (!e || e.kind === "image") return
        const cmd = e.pinned ? ["head", "-c", "4000", "--", pinsDir + "/" + e.pin]
                             : ["sh", "-c", 'cliphist decode "$1" | head -c 4000', "sh", e.id]
        Jobs.run("clip", cmd, {}, (ok, out) => { if (ok) done(out) })
    }
}
