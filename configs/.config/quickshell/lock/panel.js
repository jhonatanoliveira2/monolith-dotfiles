.pragma library
// Pure helpers of the panel lock screen (lock/LockPanel.qml): they depend only on their arguments.

// [{ id, app, icon, summary, body, critical, time }] (newest first) -> one entry per application, newest first.
// `fresh`: something in it arrived after `since` (ms), i.e. while the screen was locked.
function group(list, since) {
    const out = [], by = {}
    for (const n of list || []) {
        const key = "k" + (n.app || "?")
        let g = by[key]
        if (!g) { g = by[key] = { app: n.app || "?", icon: n.icon || "", time: n.time || 0, critical: false, fresh: false, items: [] }; out.push(g) }
        g.items.push(n)
        g.critical = g.critical || !!n.critical
        g.fresh = g.fresh || (n.time || 0) > since
        if (!g.icon) g.icon = n.icon || ""
    }
    return out
}

function line(n) { return [n.summary, n.body].filter(x => x).join(/[.!?:…]$/.test(n.summary || "") ? " " : ": ") }

// "agora", "3 min", "2 h", "4 d"; "" when the arrival time is not known (time 0)
function ago(time, now, en) {
    if (!time) return ""
    const m = Math.floor((now - time) / 60000)
    if (m < 1) return en ? "now" : "agora"
    if (m < 60) return en ? m + " min ago" : "há " + m + " min"
    const h = Math.floor(m / 60)
    if (h < 24) return en ? h + " h ago" : "há " + h + " h"
    const d = Math.floor(h / 24)
    return en ? d + " d ago" : "há " + d + " d"
}

// "0 B/s", "12 KB/s", "3.4 MB/s"
function rate(b, en) {
    const u = ["B/s", "KB/s", "MB/s", "GB/s"]
    let i = 0
    b = Math.max(0, b || 0)
    while (b >= 1000 && i < u.length - 1) { b /= 1024; i++ }
    const s = i > 0 && b < 10 ? b.toFixed(1) : String(Math.round(b))
    return (en ? s : s.replace(".", ",")) + " " + u[i]
}
// the net card's level: a thin layer at rest, logarithmic up to ~100 MB/s
function netLevel(b) { return 0.12 + 0.5 * Math.min(1, Math.log(1 + Math.max(0, b || 0) / 1024) / Math.log(1 + 100 * 1024)) }

// /proc/net/dev -> { rx, tx } of the physical links (no loopback, containers, bridges or tunnels: they would count twice)
function netTotals(text) {
    let rx = 0, tx = 0
    for (const l of String(text || "").split("\n")) {
        const m = l.match(/^\s*([^:\s]+):\s*(.*)$/)
        if (!m || !/^(en|eth|wl|ww|usb)/.test(m[1])) continue
        const f = m[2].trim().split(/\s+/)
        rx += Number(f[0]) || 0; tx += Number(f[8]) || 0
    }
    return { rx: rx, tx: tx }
}

// The next `count` forecasts at 00, 03, 06... after `now`. weather.sh's hourly list starts at the hour it was
// fetched, so entries already in the past (a cached answer) are skipped.
function nextHours(hourly, fetchedAt, now, count) {
    const start = new Date(fetchedAt); start.setMinutes(0, 0, 0)
    const out = []
    for (let i = 0; i < (hourly || []).length && out.length < count; i++) {
        const h = hourly[i]
        if (start.getTime() + i * 3600000 > now && Number(h.hour) % 3 === 0) out.push(h)
    }
    return out
}

// the hour of a forecast, "15": "15:00", or "3 PM"
function hourLabel(hour, h24) { const h = Number(hour); return h24 ? hour + ":00" : (h % 12 || 12) + (h < 12 ? " AM" : " PM") }

// GiB with one decimal: "476.9G" / "476,9G"
function gib(bytes, en) { const s = (bytes / 1073741824).toFixed(1) + "G"; return en ? s : s.replace(".", ",") }
function mmss(s) {
    s = Math.max(0, Math.floor(s || 0))
    const p = n => (n < 10 ? "0" : "") + n, h = Math.floor(s / 3600)
    return (h ? h + ":" : "") + p(Math.floor(s % 3600 / 60)) + ":" + p(s % 60)
}
// An icon-theme name a notification gives; "" for anything else (a path, an address)
function iconName(s) { s = String(s || ""); return /^[A-Za-z0-9][A-Za-z0-9._+-]*$/.test(s) ? s : "" }
// "/x" or "file:///x" -> the path; "" for anything else, such as an http address, which Qt would fetch while the
// screen is locked. lock/SafeFile.qml then decides whether the file may be opened.
function localPath(s) {
    s = String(s || "")
    if (/^file:\/\/\//.test(s)) { try { s = decodeURIComponent(s.slice(7)) } catch (e) { return "" } }
    return s[0] === "/" && !/[\n\0]/.test(s) ? s : ""
}
function inside(path, folders) { return folders.some(f => f !== "" && path.startsWith(f + "/")) }
function fileUrl(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/") }
