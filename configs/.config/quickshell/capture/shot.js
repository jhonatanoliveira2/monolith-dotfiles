.pragma library
// Pure helpers of the screenshot / recording flow (services/Capture.qml, capture/*.qml). No QML types here, so
// tests/qml/capture.qml can check them on their own.

var modes = ["region", "window", "screen", "record"]
var delays = [0, 3, 10]
var tools = ["pen", "arrow", "rect", "blur", "text"]
// the editor's inks are part of the picture, not of the interface: red is allowed in both themes
var inks = ["#d71921", "#ffffff", "#000000", "#8c8c8c"]
var sizes = [3, 6, 12]

function nextIndex(i, n, step) { return ((i + step) % n + n) % n }

// a rectangle from two corners, in any order
function rectFrom(x1, y1, x2, y2) {
    return { x: Math.min(x1, x2), y: Math.min(y1, y2), width: Math.abs(x2 - x1), height: Math.abs(y2 - y1) }
}

// the part of r inside 0,0 w x h (width 0 when they do not meet)
function clampRect(r, w, h) {
    var x = Math.max(0, r.x), y = Math.max(0, r.y)
    var x2 = Math.min(w, r.x + r.width), y2 = Math.min(h, r.y + r.height)
    if (x2 <= x || y2 <= y) return { x: 0, y: 0, width: 0, height: 0 }
    return { x: x, y: y, width: x2 - x, height: y2 - y }
}

// a monitor of `hyprctl -j monitors` in layout (logical) pixels: transforms 1, 3, 5, 7 turn it a quarter
function monitorBox(m) {
    var s = m.scale > 0 ? m.scale : 1, turned = [1, 3, 5, 7].indexOf(m.transform) >= 0
    var w = (turned ? m.height : m.width) / s, h = (turned ? m.width : m.height) / s
    return { x: m.x, y: m.y, width: Math.round(w), height: Math.round(h) }
}

// The windows that can be picked in window mode on monitor `m` (`hyprctl -j monitors` entry), from
// `hyprctl -j clients`: the active workspace and an open special workspace, mapped and not hidden, in local
// coordinates and clipped to the monitor. The topmost come first: the special workspace, floating windows,
// then the most recently focused.
function windowsOn(clients, m) {
    if (!m || !clients) return []
    var box = monitorBox(m)
    var ws = [m.activeWorkspace ? m.activeWorkspace.id : null, m.specialWorkspace && m.specialWorkspace.id ? m.specialWorkspace.id : null]
    var list = clients.filter(function (c) {
        return c && c.mapped !== false && !c.hidden && c.workspace && ws.indexOf(c.workspace.id) >= 0 && c.size && c.size[0] > 0
    })
    list.sort(function (a, b) {
        var sa = a.workspace.id < 0 ? 1 : 0, sb = b.workspace.id < 0 ? 1 : 0
        if (sa !== sb) return sb - sa
        var fa = a.floating ? 1 : 0, fb = b.floating ? 1 : 0
        if (fa !== fb) return fb - fa
        return (a.focusHistoryID === undefined ? 1e9 : a.focusHistoryID) - (b.focusHistoryID === undefined ? 1e9 : b.focusHistoryID)
    })
    var out = []
    for (var i = 0; i < list.length; i++) {
        var c = list[i]
        var r = clampRect({ x: c.at[0] - box.x, y: c.at[1] - box.y, width: c.size[0], height: c.size[1] }, box.width, box.height)
        if (r.width > 0) out.push({ x: r.x, y: r.y, width: r.width, height: r.height, title: c.title || "", cls: c["class"] || "",
                                    address: c.address || "" })
    }
    return out
}

function hitWindow(wins, x, y) {
    for (var i = 0; i < wins.length; i++) {
        var w = wins[i]
        if (x >= w.x && x < w.x + w.width && y >= w.y && y < w.y + w.height) return w
    }
    return null
}

// A selection (logical, local to the monitor) in the pixels of the frozen frame: k = frame pixels per logical
// pixel. Whole pixels, inside the frame, at least 1 x 1.
function cropPixels(r, k, iw, ih) {
    var x = Math.max(0, Math.min(iw - 1, Math.round(r.x * k))), y = Math.max(0, Math.min(ih - 1, Math.round(r.y * k)))
    var w = Math.max(1, Math.min(iw - x, Math.round(r.width * k))), h = Math.max(1, Math.min(ih - y, Math.round(r.height * k)))
    return { x: x, y: y, width: w, height: h }
}

// grim -g "x,y wxh" and gpu-screen-recorder -region WxH+X+Y take layout coordinates (as slurp prints them)
function grimGeometry(r, ox, oy) {
    return Math.round(ox + r.x) + "," + Math.round(oy + r.y) + " " + Math.round(r.width) + "x" + Math.round(r.height)
}
function gsrRegion(r, ox, oy) {
    return Math.round(r.width) + "x" + Math.round(r.height) + "+" + Math.round(ox + r.x) + "+" + Math.round(oy + r.y)
}

function pad(n, w) { var s = String(n); while (s.length < (w || 2)) s = "0" + s; return s }

// A file name from a strftime-like pattern: %Y %m %d %H %M %S %F (= %Y-%m-%d) %T (= %H-%M-%S, no colons) %s
// (epoch) %%. A "/" or a leading dot cannot sneak in a path; an empty result falls back to the default.
function fileName(fmt, d, ext) {
    var map = {
        Y: String(d.getFullYear()), m: pad(d.getMonth() + 1), d: pad(d.getDate()), H: pad(d.getHours()), M: pad(d.getMinutes()),
        S: pad(d.getSeconds()), s: String(Math.floor(d.getTime() / 1000)), "%": "%"
    }
    map.F = map.Y + "-" + map.m + "-" + map.d
    map.T = map.H + "-" + map.M + "-" + map.S
    var f = String(fmt || "").trim() || "%Y-%m-%d_%H-%M-%S"
    var out = f.replace(/%(.)/g, function (all, k) { return map[k] !== undefined ? map[k] : all })
    out = out.replace(/[\/\x00-\x1f]/g, "-").replace(/^[.\s-]+/, "").trim()
    if (out === "") return fileName("", d, ext)
    return ext ? out + "." + ext : out
}

// "~", "~/x", "$HOME/x" and a relative "x" -> absolute (a folder setting is never taken from the shell's own
// working directory); "" stays ""
function expandHome(p, home) {
    p = String(p || "").trim()
    if (p === "") return ""
    if (p === "~" || p.indexOf("~/") === 0) p = home + p.slice(1)
    else if (p.indexOf("$HOME") === 0) p = home + p.slice(5)
    else if (p.charAt(0) !== "/") p = home + "/" + p
    return p.length > 1 ? p.replace(/\/+$/, "") : p
}

// XDG_<KEY>_DIR from the text of ~/.config/user-dirs.dirs ("" when it is not there or points at HOME itself,
// which xdg-user-dirs uses to switch a folder off)
function userDir(text, key, home) {
    var re = new RegExp("^\\s*XDG_" + key + "_DIR\\s*=\\s*\"?([^\"\\n]*)\"?\\s*$", "m")
    var m = re.exec(String(text || ""))
    if (!m) return ""
    var p = expandHome(m[1], home)
    return p === home || p === "" ? "" : p
}

// gpu-screen-recorder options from the recording settings
//   o: { audio: none|output|mic|both, fps, quality: medium|high|very_high|ultra, cursor: bool, codec: auto|h264|hevc|av1 }
function recArgs(o) {
    var a = ["-f", String(Math.max(1, Math.round(Number(o.fps) || 60)))]
    a.push("-q", ["medium", "high", "very_high", "ultra"].indexOf(o.quality) >= 0 ? o.quality : "very_high")
    a.push("-cursor", o.cursor === false ? "no" : "yes")
    if (["h264", "hevc", "av1"].indexOf(o.codec) >= 0) a.push("-k", o.codec)
    var audio = { output: "default_output", mic: "default_input", both: "default_output|default_input" }[o.audio]
    if (audio) a.push("-a", audio)
    return a
}

function hex(r, g, b) {
    return "#" + [r, g, b].map(function (v) { return pad(Math.max(0, Math.min(255, Math.round(v))).toString(16)) }).join("").toUpperCase()
}

// recording time: m:ss, h:mm:ss after an hour
function duration(sec) {
    sec = Math.max(0, Math.floor(sec))
    var h = Math.floor(sec / 3600), m = Math.floor(sec / 60) % 60, s = sec % 60
    return h > 0 ? h + ":" + pad(m) + ":" + pad(s) : m + ":" + pad(s)
}

// Splits what the freeze step prints: `hyprctl -j monitors`, a line "@@", `hyprctl -j clients`.
// Returns { monitor, clients } for the monitor called `name` (monitor null when the JSON is unusable).
// ~/.local/bin/monolith-shots path: the arguments for a screenshot about to be written. o: { kind, rect (local to the
// monitor, layout px), box (the monitor), monitor, address (window mode), sort, by, split }
function sortArgs(o) {
    var a = ["--kind", ["region", "window", "screen"].indexOf(o.kind) >= 0 ? o.kind : "region"]
    var r = o.rect, b = o.box || { x: 0, y: 0 }
    if (r && r.width > 0 && r.height > 0)
        a.push("--rect", [Math.round(r.x + b.x), Math.round(r.y + b.y), Math.round(r.width), Math.round(r.height)].join(","))
    if (o.monitor) a.push("--monitor", o.monitor)
    if (o.address) a.push("--address", o.address)
    if (!o.sort) a.push("--no-sort")
    else {
        a.push("--by", o.by === "apps" ? "apps" : "games")
        if (o.split) a.push("--split-kind")
    }
    return a
}

// the folder of a file under root ("rocket-league", "desktop/screen"), "" at the top or outside it
function folderOf(path, root) {
    var r = String(root || "").replace(/\/+$/, "") + "/", p = String(path || "")
    if (r === "/" || p.indexOf(r) !== 0) return ""
    var rel = p.slice(r.length), i = rel.lastIndexOf("/")
    return i > 0 ? rel.slice(0, i) : ""
}

function parseLayout(text, name) {
    var parts = String(text || "").split("\n@@\n")
    var mons = null, clients = []
    try { mons = JSON.parse(parts[0]) } catch (e) { mons = null }
    try { clients = JSON.parse(parts[1] || "[]") } catch (e) { clients = [] }
    var m = Array.isArray(mons) ? mons.filter(function (x) { return x.name === name })[0] || null : null
    return { monitor: m, clients: Array.isArray(clients) ? clients : [] }
}
