import QtQuick
import Quickshell
import "core"
import "services"
import "menus"

// Harness for tests/test-shell.sh: what the center menu says in each theme (the Nothing theme has the improvements of
// the default one, drawn with LEDs). MenuWindow is a stub (STUB_MENU=1). Prints "RESULT key=value" lines and quits.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    function texts(o) {
        let out = []
        for (const c of (o ? o.children || [] : [])) { if (c.visible === false) continue; if (typeof c.text === "string" && c.text !== "") out.push(c.text); out = out.concat(texts(c)) }
        return out
    }
    function find(o, p) { for (const c of (o ? o.children || [] : [])) { if (c[p] !== undefined) return c; const f = find(c, p); if (f) return f } return null }
    FloatingWindow {
        implicitWidth: 800; implicitHeight: 900
        CenterMenu { id: menu; screenName: "" }
    }
    property int tab: -1
    function next() {
        if (tab === 0) {
            const t = texts(menu)
            r("command", t.filter(x => /Enter/.test(x)).join("|"))
            r("today", t.filter(x => x === "Today").length)
            r("percent", t.filter(x => /^\d+%$/.test(x)).length)
            const cal = find(menu, "weeks"); cal.year = 2026; cal.month = 0; r("weeks5", cal.weeks); cal.month = 4; r("weeks6", cal.weeks)
        } else if (tab === 1) {
            const p = find(menu, "ramFree")
            r("busy", p.busy([{ name: "a", v: 3 }, { name: "b", v: 0.01 }]).length)
            r("free", texts(menu).filter(x => x === p.ramFree + " free").length)
            r("peak", texts(menu).filter(x => /^peak /.test(x)).length)
        } else if (tab === 2) {
            const w = find(menu, "uvText")
            r("rain", [0, 5, 10, 60].map(w.rainShown).join(","))
            r("humidity", texts(menu).filter(x => /Humidity$/.test(x)).length)
        }
        if (++tab > 2) { Qt.quit(); return }
        Settings.centerTab = tab; step.restart()
    }
    Timer { id: step; interval: 500; onTriggered: root.next() }
    Timer { interval: 600; running: true; onTriggered: { r("theme", Theme.nothing ? "nothing" : "default"); root.next() } }
}
