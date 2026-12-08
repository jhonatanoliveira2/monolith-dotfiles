pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../core"
import "../widgets/model.js" as Model

// Desktop widgets: the catalogue of widget types and the placed instances (Settings.widgets, kept across
// restarts). Drawn by WidgetLayer.qml on the desktop (bottom layer, under the windows) and, in edit mode, on an
// overlay where they are dragged, resized, added and removed.
//
// Instances (widgets/model.js has the whole model and its rules): { uid, type, screen, workspace, x, y, w, h,
// shape, style, radius, opacity, options, z, locked }. The size is free, between the type's min and max; the
// content gets `k` (its size against the type's, to scale) and `layout` ("compact" / "normal" / "expanded", by
// breakpoint) and its `options`. Widgets saved with the old `size` 0..2 (small / medium / large) are migrated once,
// at start, to the same width and height (Widgets.migrate).
//
// Workspaces: every widget belongs to the workspace it was added on (entry.workspace, a Hyprland workspace id)
// and shows only there. Saved widgets keep it across restarts; ones saved before this existed are given the
// workspace their monitor shows when the shell starts (once).
//
// Temporary widgets (Widgets.addTemp, from the widget editor, Super+B): kept only in memory, so they are gone when the
// shell restarts, like a program's window; they also ignore "hide when a program is open".
//
// ── Adding a widget type ──
// 1. widgets/<Name>Widget.qml: an Item that fills its parent. It may declare any of
//      property real k: 1               size factor (1 = the type's w x h)
//      property string layout: "normal" "compact" | "normal" | "expanded"
//      property var options: ({})      the instance's options (read with a default: options.seconds !== false)
//    and should stop its timers / samplers when it is destroyed (the host destroys hidden widgets).
// 2. One entry in `types` below:
//      id       short name saved in settings.json            name, desc  [PT, EN]
//      glyph    Nerd Font code point (catalogue, editor)     file        the QML file in widgets/
//      w, h     the default size in px (k = 1)               min, max    { w, h } limits of a free resize
//      ratio    preferred width / height (0 = free)          shapes      the ones it supports, the first is the default:
//                                                                         "rect", "square", "circle", "pill"
//      options  [{ id, type: "toggle" | "choice", label: [PT, EN], def, choices: [{ v, l: [PT, EN] }] }]
// Styles (glass, card, outline, none), radius and opacity are the host's: every type has them.
Singleton {
    id: root
    property bool editing: false
    readonly property int grid: Model.grid      // positions snap to this
    readonly property var sizeNames: [["P", "S"], ["M", "M"], ["G", "L"]]

    readonly property var types: [
        { id: "clock", glyph: 0xf017, name: ["Relógio", "Clock"], desc: ["Hora e data", "Time and date"], file: "ClockWidget.qml",
          w: 320, h: 128, min: { w: 200, h: 88 }, max: { w: 720, h: 320 }, ratio: 2.5, shapes: ["rect", "pill"],
          options: [{ id: "seconds", type: "toggle", label: ["Segundos", "Seconds"], def: true },
                    { id: "date", type: "toggle", label: ["Data", "Date"], def: true }] },
        { id: "system", glyph: 0xf4bc, name: ["Sistema", "System"], desc: ["CPU, RAM e GPU", "CPU, RAM and GPU"], file: "SystemWidget.qml",
          w: 320, h: 128, min: { w: 240, h: 104 }, max: { w: 640, h: 256 }, ratio: 2.5, shapes: ["rect"],
          options: [{ id: "gpu", type: "toggle", label: ["GPU", "GPU"], def: true },
                    { id: "details", type: "toggle", label: ["Temperatura e uso", "Temperature and usage"], def: true }] },
        { id: "weather", glyph: 0xf0590, name: ["Clima", "Weather"], desc: ["Tempo agora (Open-Meteo)", "Current weather (Open-Meteo)"], file: "WeatherWidget.qml",
          w: 320, h: 128, min: { w: 220, h: 88 }, max: { w: 640, h: 256 }, ratio: 2.5, shapes: ["rect", "pill"],
          options: [{ id: "details", type: "toggle", label: ["Cidade e mín / máx", "City and min / max"], def: true }] },
        { id: "media", glyph: 0xf0ea2, name: ["Mídia", "Media"], desc: ["Música tocando e controles", "Now playing and controls"], file: "MediaWidget.qml",
          w: 320, h: 104, min: { w: 240, h: 80 }, max: { w: 640, h: 200 }, ratio: 3, shapes: ["rect", "pill"],
          options: [{ id: "cover", type: "toggle", label: ["Capa", "Cover"], def: true },
                    { id: "progress", type: "toggle", label: ["Progresso", "Progress"], def: true },
                    { id: "controls", type: "toggle", label: ["Controles", "Controls"], def: true }] },
        { id: "lyrics", glyph: 0xf0c9, name: ["Letra", "Lyrics"], desc: ["Letra karaokê da música tocando", "Karaoke lyrics of the playing song"], file: "LyricsWidget.qml",
          w: 320, h: 200, min: { w: 240, h: 120 }, max: { w: 720, h: 600 }, ratio: 1.6, shapes: ["rect"],
          options: [{ id: "header", type: "toggle", label: ["Capa e título", "Cover and title"], def: true }] }
    ]
    function type(id) { return types.find(t => t.id === id) || null }
    function name(t) { return t ? t.name[Settings.language === "en" ? 1 : 0] : "" }
    function sizeName(s) { return s >= 0 && s < 3 ? sizeNames[s][Settings.language === "en" ? 1 : 0] : "" }
    // which old preset (small / medium / large) a widget has, -1 when its size is free
    function sizeOf(w) {
        const t = w ? type(w.type) : null
        if (!t) return 1
        const d = dims(w)
        for (let i = 0; i < 3; i++) { const p = Model.presetSize(t, i); if (p.w === d.w && p.h === d.h) return i }
        return -1
    }
    // card size of a placed widget, of a type (its default size) or of a type at a preset; plus the content's k and layout
    function dims(w, size) {
        const t = type(w ? (w.type || w.id) : "")
        if (!t) return { w: 0, h: 0, k: 1, layout: "normal" }
        const d = size !== undefined ? Model.presetSize(t, size)
                : w.type === undefined ? { w: t.w, h: t.h }
                : Model.num(w.w) && Model.num(w.h) ? { w: w.w, h: w.h } : Model.normalize(w, t)
        return { w: d.w, h: d.h, k: Model.scale(t, d.w, d.h), layout: Model.layout(t, d.w, d.h) }
    }

    // empty until the saved widgets are migrated (upgrade), so they are drawn once, in the current format
    readonly property var list: upgraded ? (Settings.widgets || []).filter(w => w && type(w.type)) : []
    // widgets of one monitor; those of a monitor that is not connected show on the first one
    function onScreen(screenName) {
        const names = Quickshell.screens.map(s => s.name)
        const first = Quickshell.screens.length > 0 ? Quickshell.screens[0].name : ""
        return list.filter(w => w.screen === screenName || (names.indexOf(w.screen) < 0 && screenName === first))
    }

    // the saved widgets of one monitor on one workspace
    function onWorkspace(screenName, workspaceId) { return onScreen(screenName).filter(w => w.workspace === undefined || w.workspace === workspaceId) }
    function activeWorkspaceOf(screenName) {
        const mon = Hyprland.monitors.values.find(m => m.name === screenName) || Hyprland.focusedMonitor
        return mon && mon.activeWorkspace ? mon.activeWorkspace.id : undefined
    }
    // saved widgets, as soon as settings.json is read: the old `size` presets become w / h and every field is
    // filled in (model.js); entries of unknown types stay as they are
    property bool upgraded: false
    function upgrade() {
        const m = Model.migrate(Settings.widgets || [], type)
        if (m.changed) { Settings.widgets = m.list; console.log("[widgets] saved widgets migrated to the free-size model") }
        upgraded = true
    }
    Connections { target: Settings; function onLoadedOnce() { root.upgrade() } }
    Component.onCompleted: if (Settings.loaded) upgrade()
    // widgets saved before workspaces existed go on the workspace their monitor shows now (needs Hyprland: retried)
    function migrate() {
        if (!Settings.loaded) return false
        if (!(Settings.widgets || []).some(w => w && w.workspace === undefined)) return true
        if (!Hyprland.focusedMonitor || !Hyprland.focusedMonitor.activeWorkspace) return false
        Settings.widgets = (Settings.widgets || []).map(w => !w || w.workspace !== undefined ? w
            : Object.assign({}, w, { workspace: activeWorkspaceOf(w.screen) !== undefined ? activeWorkspaceOf(w.screen) : 1 }))
        console.log("[widgets] saved widgets assigned to their monitor's current workspace")
        return true
    }
    Timer { id: migrateSoon; interval: 500; repeat: true; running: true; property int tries: 0
            onTriggered: if (root.migrate() || ++tries > 40) stop() }

    property var temps: []               // instances (model.js) with temp: true
    function tempsOn(workspaceId) { return temps.filter(w => w.workspace === workspaceId) }

    function newUid() { return Date.now().toString(36) + Math.floor(Math.random() * 1e4).toString(36) }
    function add(typeId, screenName) {
        const t = type(typeId)
        const scr = Quickshell.screens.find(s => s.name === screenName) || Quickshell.screens[0]
        if (!t || !scr) return
        const ws = activeWorkspaceOf(scr.name)
        const spot = freeSpot(scr, dims(t), "", [], ws)
        const w = Model.normalize({ uid: newUid(), type: typeId, screen: scr.name, workspace: ws !== undefined ? ws : 1, x: spot.x, y: spot.y,
                                    w: t.w, h: t.h, z: Model.nextZ(list) }, t)
        console.log("[widgets] add", typeId, "on", scr.name, "at", w.x + "," + w.y)
        Settings.widgets = (Settings.widgets || []).concat([w])
    }
    // a temporary widget on the current workspace of a monitor (default: the focused one)
    function addTemp(typeId, screenName) {
        const t = type(typeId)
        const mon = screenName ? Hyprland.monitors.values.find(m => m.name === screenName) || null : Hyprland.focusedMonitor
        const scr = mon ? Quickshell.screens.find(s => s.name === mon.name) : Quickshell.screens[0]
        if (!t || !scr || !mon || !mon.activeWorkspace) return
        const ws = mon.activeWorkspace.id
        const spot = freeSpot(scr, dims(t), "", tempsOn(ws), ws)
        console.log("[widgets] temporary", typeId, "on workspace", ws)
        temps = temps.concat([Model.normalize({ uid: newUid(), type: typeId, screen: scr.name, workspace: ws, x: spot.x, y: spot.y,
                                                w: t.w, h: t.h, z: Model.nextZ(temps), temp: true }, t)])
    }
    // first place (left to right, top to bottom, 24 px margin) where a `d`-sized widget overlaps no other one
    // (of the same workspace, when given)
    function freeSpot(scr, d, skipUid, extra, ws) {
        const others = (ws === undefined ? onScreen(scr.name) : onWorkspace(scr.name, ws)).concat(extra || []).filter(o => o.uid !== skipUid).map(o => Object.assign({ x: o.x, y: o.y }, dims(o)))
        const m = 24, top = 128            // below the edit toolbar
        const free = (x, y) => others.every(o => x + d.w + m <= o.x || o.x + o.w + m <= x || y + d.h + m <= o.y || o.y + o.h + m <= y)
        for (let y = top; y + d.h <= scr.height - m; y += grid * 2)
            for (let x = m; x + d.w <= scr.width - m; x += grid * 2)
                if (free(x, y)) return { x: x, y: y }
        return { x: Math.round((scr.width - d.w) / 2 / grid) * grid, y: Math.round(scr.height / 3 / grid) * grid }
    }
    // changes go to the list that holds the widget: Settings (saved) or `temps` (memory only); saved entries of a
    // type this version does not know are kept
    function change(uid, f) {
        if (temps.some(w => w.uid === uid)) temps = temps.map(w => w.uid === uid ? f(w) : w).filter(w => w)
        else Settings.widgets = (Settings.widgets || []).map(w => w && w.uid === uid ? f(w) : w).filter(w => w)
    }
    function remove(uid) { console.log("[widgets] remove", uid); change(uid, w => null) }
    function move(uid, x, y) {
        const snap = v => Math.max(0, Math.round(v / grid) * grid)
        change(uid, w => Object.assign({}, w, { x: snap(x), y: snap(y) }))
    }
    // a free size (kept within the type's limits and the shape) and on screen: a widget that would run past the edge
    // is pulled back in
    function setSize(uid, w, h) {
        change(uid, e => {
            const t = type(e.type)
            if (!t) return e
            const d = Model.fit(t, e.shape, w, h)
            const scr = Quickshell.screens.find(s => s.name === e.screen) || Quickshell.screens[0]
            const x = scr ? Math.max(0, Math.min(e.x, scr.width - d.w)) : e.x
            const y = scr ? Math.max(0, Math.min(e.y, scr.height - d.h)) : e.y
            return Object.assign({}, e, { w: d.w, h: d.h, x: x, y: y })
        })
    }
    // one of the old presets: small / medium / large (Settings > Widgets)
    function resize(uid, size) {
        const e = list.concat(temps).find(w => w.uid === uid)
        const t = e ? type(e.type) : null
        if (t) { const p = Model.presetSize(t, size); setSize(uid, p.w, p.h) }
    }
    // one field (shape, style, radius, opacity, locked, z), normalized again (a circle becomes 1:1...)
    function set(uid, key, value) {
        change(uid, e => { const t = type(e.type); const o = {}; o[key] = value; return t ? Model.normalize(Object.assign({}, e, o), t) : e })
    }
    function setOption(uid, id, value) {
        change(uid, e => { const o = Object.assign({}, e.options || {}); o[id] = value; return Object.assign({}, e, { options: o }) })
    }
    function edit(on) {
        editing = on
        console.log("[widgets] edit mode", on ? "on" : "off")
        if (on) { Popups.close(); Popups.closeApp() }
    }
}
