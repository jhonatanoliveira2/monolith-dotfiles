import QtQuick
import QtQuick.Layouts
import Quickshell
import "core"
import "services"
import "modules"

// Harness for tests/test-shell.sh: what the bar's modules say and how a zone groups them. The default theme on a
// horizontal bar names its readings, keeps the network quiet while it is online, dims the seconds, puts the
// notification count in a pill and leaves more room between groups; the Nothing theme and a vertical bar stay as
// they were. The readings are set by hand (showSysmon and animations are off in the test's settings.json).
ShellRoot {
    id: root
    readonly property bool vertical: Settings.barVertical

    function texts(item, out) {
        out = out || []
        for (const c of item.children) {
            if (!c.visible) continue
            if (c.text !== undefined && c.font !== undefined) out.push(c)
            texts(c, out)
        }
        return out
    }
    function glyph(t) { return String(t.text).codePointAt(0) >= 0xe000 }     // icons of the Nerd Font
    function words(item) { return texts(item).filter(t => String(t.text) !== "" && !glyph(t)) }
    function say(item) { return words(item).map(t => t.text).join(",") }
    function white(item) { return texts(item).filter(t => Qt.colorEqual(t.color, BarTheme.white)).map(t => glyph(t) ? "icon" : t.text).join(",") }
    function shape(item) { return words(item).map(t => String(t.text).replace(/\d/g, "0")).join("|") }
    function find(item, test) {
        for (const c of item.children) {
            if (test(c)) return c
            const f = find(c, test)
            if (f) return f
        }
        return null
    }
    function inPill(item) { const t = words(item)[0]; return !!t && t.parent.radius === 8 && Qt.colorEqual(t.parent.color, BarTheme.foreground) }
    function net(kind, online) { Net.fb = { kind: kind, device: "", connection: "", signal: 0, online: online, wifi: null, networks: [] } }
    // the room before each visible module of the zone: "sysmon:0 bell:4"
    function leads(z) {
        const name = { stats: "sysmon", network: "network", audio: "volume", notifications: "bell" }
        return z.children.filter(c => c.menu !== undefined && c.visible).map(c => (name[c.menu] || c.menu) + ":" + c.Layout.leftMargin).join(" ")
    }
    function notify(n, then) {
        Jobs.run("test", ["sh", "-c", "for i in $(seq " + n + "); do gdbus call --session --dest org.freedesktop.Notifications "
            + "--object-path /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify "
            + "test 0 '' \"n$i\" body '[]' '{}' 300 >/dev/null || exit 1; done"], { timeout: 12000 }, ok => { if (!ok) console.log("RESULT sent=false"); then() })
    }

    QtObject { id: win; readonly property bool vertical: root.vertical; readonly property string screenName: "TEST" }
    FloatingWindow {
        visible: true
        implicitWidth: 900; implicitHeight: 600
        color: "black"
        Grid {
            columns: 1
            SysMon { id: sys }
            NetworkButton { id: wire }
            Clock { id: time }
            BellButton { id: bell }
            Player { id: player }
            Zone { id: zone; win: win; name: "end" }
        }
    }

    Timer {
        interval: 700; running: true
        onTriggered: {
            console.log("RESULT theme=" + (Theme.nothing ? "nothing" : "default") + "/" + (root.vertical ? "vertical" : "horizontal"))

            Stats.cpuTemp = 60; Stats.gpuTemp = 45; Stats.ramPct = 36
            console.log("RESULT sysmon=" + root.say(sys) + " white:" + root.white(sys))
            Stats.cpuTemp = 85
            console.log("RESULT warm=" + root.white(sys))
            Stats.cpuTemp = 92
            console.log("RESULT hot=" + root.white(sys) + " bold:" + root.words(sys).filter(t => t.font.weight === Font.Bold).map(t => t.text).join(",") + " alert:" + sys.alert)
            Stats.gpuTemp = -1
            console.log("RESULT nogpu=" + root.say(sys))
            const unitAt = () => { const u = root.words(sys).find(t => t.text === "%"); return u ? u.x : -1 }
            const wide = unitAt()
            Stats.ramPct = 7
            console.log("RESULT still=" + (wide > 0 && unitAt() === wide))

            root.net("wired", true)
            console.log("RESULT online=" + root.say(wire) + " white:" + root.white(wire))
            root.net("wired", false)
            console.log("RESULT nointernet=" + root.say(wire) + " white:" + root.white(wire))
            root.net("none", false)
            console.log("RESULT offline=" + root.say(wire) + " white:" + root.white(wire))

            const clocks = [root.shape(time)]
            Settings.clock24 = false; clocks.push(root.shape(time).replace(/^0+:/, "0:").replace(/[AP]M$/, "XM")); Settings.clock24 = true
            Settings.clockCustom = "HH.mm:ss"; clocks.push(root.shape(time)); Settings.clockCustom = ""
            Settings.clockSep = " "; Settings.clockDate = "dd/MM"; clocks.push(root.shape(time)); Settings.clockDate = ""
            Settings.clockSeconds = false; clocks.push(root.shape(time))
            console.log("RESULT clock=" + clocks.join(" / "))

            const cover = root.find(player, c => c.fallback !== undefined && c.frontIsA !== undefined)
            console.log("RESULT cover=" + (cover ? cover.layer.enabled : "none"))

            zoneSteps.start()
        }
    }
    // a changed layout builds its modules, so each one is read on a later turn
    Timer {
        id: zoneSteps
        property int step: 0
        // no battery and no player here: both are in the layout, hidden, and must not count as a neighbour
        readonly property var layouts: [["sysmon", "network", "volume", "bell"], ["battery", "bell", "volume", "network", "sysmon"], ["sysmon", "battery", "volume"]]
        interval: 150; repeat: true; triggeredOnStart: true
        onTriggered: {
            if (step > 0) console.log("RESULT zone" + step + "=" + root.leads(zone))
            if (step < layouts.length) { Settings.barModules = { start: [], center: [], end: layouts[step] }; step++; return }
            stop()
            console.log("RESULT bell0=" + root.say(bell))
            root.notify(3, () => few.start())
        }
    }
    Timer {
        id: few; interval: 200
        onTriggered: {
            console.log("RESULT bell3=" + root.say(bell) + " pill:" + root.inPill(bell))
            Settings.dnd = true
            console.log("RESULT quiet=" + root.say(bell))
            Settings.dnd = false
            root.notify(97, () => many.start())
        }
    }
    Timer { id: many; interval: 200; onTriggered: { console.log("RESULT bell100=" + root.say(bell)); Qt.quit() } }
}
