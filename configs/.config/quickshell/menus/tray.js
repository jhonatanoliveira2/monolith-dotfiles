.pragma library
// Tray menu helpers (menus/TrayMenu.qml): no QML, no I/O, tested by tests/qml/tray.qml. An entry is a QsMenuEntry;
// the rules look only at what an entry is, never at which app it belongs to.

// An entry's text on one line, without shortcut marks. Quickshell already resolves the "_" marks of the D-Bus menu
// ("_Quit", "my__file"), so a "_" that is left is part of the name; a "&" passes through untouched. "&&" is a real
// "&"; a single one is a mark when a letter or digit follows, unless it joins two capitals or digits (R&D, AT&T).
function clean(text) {
    var s = String(text || "").replace(/\s*[\t\r\n]+\s*/g, " ").trim()
    var out = "", marked = false
    for (var i = 0; i < s.length; i++) {
        if (s[i] !== "&") { out += s[i]; continue }
        if (s[i + 1] === "&") { out += "&"; i++; continue }
        if (!marked && isWord(s[i + 1]) && !(isCapital(s[i - 1]) && isCapital(s[i + 1]))) marked = true
        else out += "&"
    }
    return out
}
// letters of any alphabet with two cases, and digits (QML's JavaScript has no \p{L})
function isWord(c) { return !!c && (/[0-9]/.test(c) || c.toLowerCase() !== c.toUpperCase()) }
function isCapital(c) { return isWord(c) && c === c.toUpperCase() }

// The app's name for the header: its title, else its tooltip's, else the id without the "_status_icon_1" that
// Chromium (and so every Electron app) adds to it.
function appName(title, tooltip, id) {
    return clean(title) || clean(tooltip) || String(id || "").replace(/(.)_status_icon_\d+$/, "$1")
}

// "<label>: <N>%" or "<label>: <N>% · <detail>", N from 0 to 100 -> { label, pct, detail }; anything else -> null
function meter(text) {
    var m = /^(.+?): (\d{1,2}|100)%(?: · (.+))?$/.exec(clean(text))
    return m ? { label: m[1], pct: Number(m[2]), detail: m[3] || "" } : null
}

function kind(entry) {
    if (!entry) return ""
    return entry.isSeparator ? "separator" : !entry.enabled && meter(entry.text) ? "meter" : "item"
}

// The entries in display order -> { rows, note }. Separators are kept only between two groups. With `lift` (the
// root menu) the first information block (a group of disabled entries with at least one meter) goes to the top, and
// when exactly one of its entries is not a meter, that one is the `note`: the header shows it, not the rows.
function arrange(entries, lift) {
    var groups = [], separators = [], open = false
    for (var i = 0; i < entries.length; i++) {
        var e = entries[i]
        if (!e) continue
        if (e.isSeparator) { separators.push(e); open = false; continue }
        if (!open) { groups.push([]); open = true }
        groups[groups.length - 1].push(e)
    }
    var isMeter = function (e) { return kind(e) === "meter" }
    var note = null
    var at = lift ? groups.findIndex(function (g) { return g.some(isMeter) && g.every(function (e) { return !e.enabled }) }) : -1
    if (at >= 0) {
        var info = groups.splice(at, 1)[0]
        var plain = info.filter(function (e) { return !isMeter(e) })
        if (plain.length === 1) { note = plain[0]; info = info.filter(isMeter) }
        groups.unshift(info)
    }
    var rows = []
    groups.forEach(function (g, n) { rows = rows.concat(n > 0 ? [separators[n - 1]] : [], g) })
    return { rows: rows, note: note }
}
