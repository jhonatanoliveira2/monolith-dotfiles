import QtQuick
import Quickshell
import "core"
import "services"
import "settings"
import "menus"

// Harness for tests/test-shell.sh: a Wi-Fi password half typed survives what a scan changes (signal, order, a network
// more), on Settings > Network and in the bar's menu. No NetworkManager here, so the networks are written by hand.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    function nets(home, cafe, extra) {
        const n = (s, sig) => ({ ssid: s, signal: sig, secure: true, active: false, known: false, busy: false, obj: null })
        Net.fb = { kind: "none", device: "", connection: "", signal: 0, online: false, scanning: false,
                   wifi: { name: "wlan0", path: "/w", powered: true, hardware: true, scanning: false }, networks: [n("Home", home), n("Cafe", cafe)].concat(extra ? [n("New", 99)] : []) }
    }
    function find(o, test) {
        if (!o) return null
        if (test(o)) return o
        for (const c of o.children || []) { const f = find(c, test); if (f) return f }
        return find(o.contentItem && o.contentItem !== o.parent ? o.contentItem : null, test)
    }
    function field(o) { return find(o, x => x.echoMode === TextInput.Password && x.visible && x.parent.visible) }
    function shows(o, text) { return find(o, x => x.visible && typeof x.text === "string" && x.text.indexOf(text) >= 0) !== null }
    function holder(o) { return find(o, x => x.pending !== undefined && x.visible && typeof x.pending === "string") }

    Item {
        width: 800; height: 900
        PageNetwork { id: page; width: 700 }
        NetworkMenu { id: menu; width: 340; height: 800 }
    }
    Timer {
        interval: 900; running: true
        onTriggered: {
            for (const w of [["page", page], ["menu", menu.content]]) {
                root.nets(70, 40, false)
                root.holder(w[1]).pending = "Home"
                const f = root.field(w[1])
                if (!f) { root.r(w[0], "no field"); continue }
                f.text = "half typ"
                root.nets(30, 80, true)
                const g = root.field(w[1])
                root.r(w[0], (g ? g.text : "gone") + "/" + root.shows(w[1], "30%") + "/" + root.shows(w[1], "New"))
                root.holder(w[1]).pending = ""
            }
            Qt.quit()
        }
    }
}
