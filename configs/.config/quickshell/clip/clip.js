.pragma library
// Clipboard history helpers (services/Clipboard.qml, clip/ClipboardMenu.qml): no QML, no I/O, tested by
// tests/qml/clip.qml. Entries come from `cliphist list` ("<id>\t<preview>", newest first); cliphist's preview is
// the content on one line (runs of whitespace become one space) cut at 100 characters, or
// "[[ binary data 21 KiB png 800x240 ]]" for images and other binary data.

var filters = ["all", "text", "links", "images", "pinned"]

// "<id>\t<preview>" lines -> [{ id, preview }] (lines without a tab are skipped)
function parseList(text) {
    var out = []
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        var l = lines[i], t = l.indexOf("\t")
        if (t <= 0) continue
        out.push({ id: l.slice(0, t), preview: l.slice(t + 1) })
    }
    return out
}

function isBinary(p) { return /^\[\[ binary data .* \]\]$/.test(String(p || "")) }

// "[[ binary data 21 KiB png 800x240 ]]" -> { size: "21 KiB", fmt: "png", w: 800, h: 240 }; null when it is no image
function imageInfo(p) {
    var m = /^\[\[ binary data (.+?) (png|jpe?g|webp|gif|bmp|avif|tiff?|jxl) (\d+)x(\d+) \]\]$/i.exec(String(p || ""))
    return m ? { size: m[1], fmt: m[2].toLowerCase(), w: Number(m[3]), h: Number(m[4]) } : null
}
// size of other binary data: "[[ binary data 3 KiB ]]" -> "3 KiB"
function binarySize(p) {
    var m = /^\[\[ binary data (\d+(?:\.\d+)? \w+)/.exec(String(p || ""))
    return m ? m[1] : ""
}
function imageMime(fmt) {
    var f = String(fmt || "png").toLowerCase()
    if (f === "jpg") f = "jpeg"
    if (f === "tif") f = "tiff"
    return "image/" + f
}

// a colour written as #rgb, #rrggbb, #rrggbbaa (CSS order), rgb() / rgba(): the QML colour string, else ""
function colorOf(p) {
    var s = String(p || "").trim()
    var m = /^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.exec(s)
    if (m) {
        var h = m[1]
        if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2]
        if (h.length === 8) h = h.slice(6) + h.slice(0, 6)      // CSS #RRGGBBAA -> Qt #AARRGGBB
        return "#" + h.toLowerCase()
    }
    m = /^rgba?\(\s*(\d{1,3})\s*[, ]\s*(\d{1,3})\s*[, ]\s*(\d{1,3})\s*(?:[,/]\s*(\d*\.?\d+)(%?)\s*)?\)$/i.exec(s)
    if (!m) return ""
    var c = [Number(m[1]), Number(m[2]), Number(m[3])]
    if (c[0] > 255 || c[1] > 255 || c[2] > 255) return ""
    var hx = function (v) { return ("0" + Math.round(v).toString(16)).slice(-2) }
    var rgb = hx(c[0]) + hx(c[1]) + hx(c[2])
    if (m[4] === undefined || m[4] === "") return "#" + rgb
    var a = Number(m[4]) / (m[5] === "%" ? 100 : 1)
    if (!(a >= 0 && a <= 1)) return ""
    return "#" + hx(a * 255) + rgb
}

var shellWords = /^(sudo|doas|git|cd|ls|cat|cp|mv|rm|mkdir|chmod|chown|ln|echo|export|source|qs|quickshell|hyprctl|pacman|paru|yay|nix|nixos-rebuild|home-manager|npm|npx|pnpm|yarn|bun|cargo|go|python3?|pip|make|cmake|docker|podman|kubectl|systemctl|journalctl|ssh|scp|rsync|curl|wget|sh|bash|zsh|fish|grep|rg|find|sed|awk|jq|tar|unzip)\s/

// one of: image, file, link, color, code, text
function kind(p) {
    var s = String(p || "").trim()
    if (imageInfo(s)) return "image"
    if (isBinary(s)) return "file"
    if (/^file:\/\/\S+/.test(s)) return "file"                    // text/uri-list: copied files (one or more)
    if (/^(~|\/)[^\s]*$/.test(s) && s.length > 1) return "file"  // a single path
    if (colorOf(s)) return "color"
    if (/^(https?|ftp):\/\/\S+$/i.test(s) || /^www\.[^\s.]+\.\S+$/i.test(s) || /^mailto:\S+@\S+$/i.test(s)) return "link"
    return isCode(s) ? "code" : "text"
}
// code: a shell command, or two signs of a programming language (prose rarely has both)
function isCode(s) {
    if (shellWords.test(s) || /^\$ \S/.test(s) || /^#!\//.test(s)) return true
    var signs = 0
    if (/[{}]/.test(s)) signs++
    if (/;\s*($|\S)/.test(s) && /[=(){}]/.test(s)) signs++
    if (/=>|->|::|:=|===|!=|&&|\|\||<\/?\w+>/.test(s)) signs++
    if (/(^|\s)(function|const|let|var|def|class|import|export|return|fn|pub|struct|impl|local|elif|#include|SELECT|FROM)\s/.test(s)) signs++
    if (/\w\([^()]*\)/.test(s) && /[=;{]/.test(s)) signs++
    return signs >= 2
}

// filter by chip and search text (case-insensitive, every word must appear in the preview or the type)
function matches(e, filter, query) {
    if (filter === "text" && (e.kind === "link" || e.kind === "image")) return false
    if (filter === "links" && e.kind !== "link") return false
    if (filter === "images" && e.kind !== "image") return false
    if (filter === "pinned" && !e.pinned) return false
    var q = String(query || "").trim().toLowerCase()
    if (!q) return true
    var hay = (String(e.preview || "") + " " + e.kind).toLowerCase()
    var words = q.split(/\s+/)
    for (var i = 0; i < words.length; i++) if (hay.indexOf(words[i]) < 0) return false
    return true
}

// "<ms>\t<id>" lines (hypr/scripts/clipboard.sh appends one per stored copy) -> { id: ms }; the last line wins
function parseTimes(text) {
    var m = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
        var p = lines[i].split("\t")
        if (p.length < 2 || !/^\d+$/.test(p[0]) || p[1] === "") continue
        m[p[1]] = Number(p[0])
    }
    return m
}

// how long ago, short: "now", "5m", "2h", "3d", "4w" (PT: "agora", "5min", "2h", "3d", "4sem"); "" when unknown
function ago(ms, now, lang) {
    if (!ms || !(ms > 0)) return ""
    var en = lang === "en"
    var s = Math.max(0, Math.floor((now - ms) / 1000))
    if (s < 60) return en ? "now" : "agora"
    if (s < 3600) return Math.floor(s / 60) + (en ? "m" : "min")
    if (s < 86400) return Math.floor(s / 3600) + "h"
    if (s < 86400 * 14) return Math.floor(s / 86400) + "d"
    return Math.floor(s / (86400 * 7)) + (en ? "w" : "sem")
}

// bytes -> "12 B", "1.2 KiB", "3 MiB"
function bytes(n) {
    n = Number(n) || 0
    if (n < 1024) return n + " B"
    var u = ["KiB", "MiB", "GiB"], i = -1
    do { n /= 1024; i++ } while (n >= 1024 && i < u.length - 1)
    return (n < 10 ? Math.round(n * 10) / 10 : Math.round(n)) + " " + u[i]
}

// Ctrl+V pastes everywhere but in terminals, where it is Ctrl+Shift+V. `extra` is the user's terminal command.
var terminals = ["kitty", "foot", "footclient", "alacritty", "ghostty", "com.mitchellh.ghostty", "org.wezfurlong.wezterm",
                 "wezterm", "konsole", "org.kde.konsole", "org.gnome.console", "kgx", "gnome-terminal-server",
                 "org.gnome.terminal", "xterm", "uxterm", "urxvt", "st", "st-256color", "tilix", "com.gexperts.tilix",
                 "terminator", "xfce4-terminal", "lxterminal", "qterminal", "com.raggesilver.blackbox", "rio",
                 "dev.warp.warp", "contour", "io.elementary.terminal", "ptyxis", "org.gnome.ptyxis"]
function isTerminal(cls, extra) {
    var c = String(cls || "").toLowerCase()
    if (!c) return false
    if (terminals.indexOf(c) >= 0) return true
    var t = String(extra || "").trim().split(/\s+/)[0].split("/").pop().toLowerCase()
    return t !== "" && (c === t || c.split(".").pop() === t)
}
function pasteMods(cls, extra) { return isTerminal(cls, extra) ? "CTRL SHIFT" : "CTRL" }

// "a, b ,c" -> ["a", "b", "c"] (lower case, for the ignored apps)
function list(s) {
    return String(s || "").split(/[,\n]/).map(function (x) { return x.trim().toLowerCase() }).filter(function (x) { return x !== "" })
}

// the merged list: pins first (newest pin first), then the history without what is pinned (same preview)
function merge(pins, entries, times) {
    var out = [], seen = {}
    var ps = (pins || []).slice().sort(function (a, b) { return (b.time || 0) - (a.time || 0) })
    for (var i = 0; i < ps.length; i++) {
        var p = ps[i]
        seen[p.preview] = true
        out.push({ key: "p:" + p.key, id: "", pin: p.key, pinned: true, preview: p.preview, kind: p.kind || kind(p.preview),
                   mime: p.mime || "", time: p.time || 0 })
    }
    for (var j = 0; j < (entries || []).length; j++) {
        var e = entries[j]
        if (seen[e.preview]) continue
        out.push({ key: "h:" + e.id, id: e.id, pin: "", pinned: false, preview: e.preview, kind: kind(e.preview), mime: "",
                   time: (times || {})[e.id] || 0 })
    }
    return out
}

// the details under an entry (size / dimensions, age); the menu puts the translated type first
function meta(e, now, lang) {
    var parts = []
    var im = imageInfo(e.preview)
    if (im) { parts.push(im.w + "×" + im.h); parts.push(im.fmt.toUpperCase()); parts.push(im.size) }
    else if (e.kind === "file" && isBinary(e.preview)) parts.push(binarySize(e.preview))
    var a = ago(e.time, now, lang)
    if (a) parts.push(a)
    return parts
}

// a pin's file name: time + random, safe in a path
function pinKey(now, rnd) { return String(now) + "-" + Math.floor((rnd === undefined ? Math.random() : rnd) * 1e6) }
