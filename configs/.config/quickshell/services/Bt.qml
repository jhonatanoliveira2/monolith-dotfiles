pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import "../core"

// BlueZ through Quickshell's native D-Bus backend (Quickshell.Bluetooth). Shared by the bar button,
// the menu and the Settings page: sorting, pair -> trust -> connect, discovery that stops by itself,
// and a short error line when an operation does not complete.
//
// Pairing agent: Quickshell.Bluetooth does not register an org.bluez.Agent1, and without one BlueZ
// rejects every pairing that needs a confirmation, passkey or PIN ("Authentication Rejected"; Blueman
// works because blueman-applet registers its own). A persistent bluetoothctl is registered as the
// default agent (under a pty from script(1): its agent prompts only run in an interactive shell). Its
// prompts become `request`, answered with reply(); it also retries a failed pairing by itself.
//
// Errors: BlueZ method errors are not exposed to QML, so results are read from the state: a connect that
// falls back to Disconnected (or a disconnect back to Connected) fails at once; anything left hanging is
// reported by the `watch` timeout. Commands (rfkill) go through Jobs; the agent restarts with a growing
// pause and logs why it stopped. Without an adapter, diagnose() tells a stopped bluetoothd from no hardware.
Singleton {
    id: root
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool present: adapter !== null && adapter !== undefined
    readonly property bool enabled: present && adapter.enabled
    readonly property bool blocked: present && adapter.state === BluetoothAdapterState.Blocked
    // what the user asked for: BlueZ may report Discovering=false for a moment right after
    // StartDiscovery (or drop it while the controller settles), so the UI follows the request
    property bool wantScan: false
    property int scanRetries: 0
    readonly property bool discovering: present && enabled && (wantScan || adapter.discovering)
    readonly property bool anyConnected: devices.some(d => d.connected)
    // nameless devices (only an address) are noise while scanning: keep them only when paired
    readonly property var devices: Bluetooth.devices.values
        .filter(d => d.paired || d.connected || (d.name && d.name !== d.address.replace(/:/g, "-")))
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || String(a.name).localeCompare(String(b.name)))
    property string message: ""
    property var target: null                 // device of the operation being watched
    property string op: ""                    // what was asked of it: pair | connect | disconnect
    property bool sawBusy: false              // BlueZ started the operation (Connecting / Disconnecting seen)
    property bool retried: false              // the target's pairing was already retried through bluetoothctl

    // ── agent state ──
    property bool agentReady: false           // bluetoothctl is the default agent
    // {kind: "confirm" | "passkey" | "pin" | "display" | "authorize" | "service", code, device}
    property var request: null
    property string agentBuf: ""
    property string agentLast: ""             // last line from the agent, for the log when it stops
    property int agentFails: 0

    function setEnabled(on) {
        message = ""
        if (!present) { diagnose(); return }
        if (blocked && on) {
            Jobs.run("bt", ["rfkill", "unblock", "bluetooth"], { timeout: 5000 }, (ok, out, err) => {
                if (!ok) root.message = Strings.t("btPowerFail") + ": " + (Jobs.firstLine(err) || "rfkill")
            })
            return
        }
        adapter.enabled = on
        powerCheck.want = on
        powerCheck.restart()
    }
    // the adapter did not follow (hard block, firmware, bluetoothd refusing): say so instead of a dead switch
    Timer {
        id: powerCheck
        property bool want: false
        interval: 4000
        onTriggered: {
            if (!root.present || root.adapter.enabled === want) return
            console.warn("[bt] adapter", root.adapter.name, "did not switch", want ? "on" : "off", "- state:", BluetoothAdapterState.toString(root.adapter.state))
            if (want) root.message = Strings.t("btPowerFail") + " (" + BluetoothAdapterState.toString(root.adapter.state) + ")"
        }
    }
    // no adapter: is bluetoothd running at all? (logged, and shown when the user acts)
    function diagnose() {
        Jobs.run("bt", ["gdbus", "call", "--system", "--dest", "org.freedesktop.DBus", "--object-path", "/org/freedesktop/DBus",
                        "--method", "org.freedesktop.DBus.NameHasOwner", "org.bluez"], { timeout: 5000 }, (ok, out) => {
            if (!ok || root.present) return
            const running = out.indexOf("true") >= 0
            root.message = Strings.t(running ? "btNoAdapter" : "btNoService")
            console.warn("[bt]", running ? "bluetoothd is running but reports no adapter" : "bluetoothd (org.bluez) is not running")
        })
    }
    // Discovery costs power and radio time: it stops 60 s after the last request.
    function scan(on) {
        if (!enabled) { if (on) message = Strings.t(present ? "btTurnOn" : "btNoAdapter"); return }
        wantScan = on
        scanRetries = 0
        retryScan.stop()
        adapter.discovering = on
        // BlueZ may refuse to start (busy with a connection): retryScan checks shortly and asks again
        if (on) { stopScan.restart(); retryScan.restart() } else stopScan.stop()
    }

    function status(d) {
        if (d.pairing) return Strings.t("pairing")
        if (d.state === BluetoothDeviceState.Connecting) return Strings.t("connecting")
        if (d.state === BluetoothDeviceState.Disconnecting) return Strings.t("disconnecting")
        if (d.connected) return Strings.t("connected") + (d.batteryAvailable ? "  ·  " + Math.round(d.battery * 100) + "%" : "")
        return d.paired ? Strings.t("paired") : Strings.t("new")
    }
    function busy(d) { return d.pairing || d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting }
    function label(d) { return d ? String(d.name || d.address) : "" }

    // left click: connect / disconnect (pairs new devices first)
    function activate(d) {
        if (!d || busy(d)) return
        message = ""
        target = d
        retried = false
        sawBusy = false
        op = !d.paired ? "pair" : d.connected ? "disconnect" : "connect"
        if (!d.paired) {
            if (!adapter.pairable) adapter.pairable = true
            d.pair()
            watch.restart()
            return
        }
        if (d.connected) d.disconnect()
        else { if (!d.trusted) d.trusted = true; d.connect() }
        watch.restart()
    }
    function forget(d) {
        if (!d || !(d.paired || d.trusted)) return
        if (target === d) { watch.stop(); target = null }
        console.log("[bt] removing", label(d), d.address)
        d.forget()
    }
    // the same operations one by one (Settings: each device's own buttons)
    function pair(d) {
        if (!d || d.paired || busy(d)) return
        message = ""; target = d; retried = false; sawBusy = false; op = "pair"
        if (!adapter.pairable) adapter.pairable = true
        d.pair()
        watch.restart()
    }
    function connect(d) {
        if (!d || d.connected || busy(d)) return
        if (!d.paired) { pair(d); return }
        message = ""; target = d; sawBusy = false; op = "connect"
        d.connect()
        watch.restart()
    }
    function disconnect(d) {
        if (!d || !d.connected || busy(d)) return
        message = ""; target = d; sawBusy = false; op = "disconnect"
        d.disconnect()
        watch.restart()
    }
    // Trusted: BlueZ lets the device connect by itself, and monolith-bt-reconnect brings it back after a boot,
    // a resume or a link loss; an untrusted device is never reconnected without a click
    function setTrusted(d, on) { if (d && d.trusted !== on) d.trusted = on }
    // BlueZ can refuse it (org.bluez.Error.Failed, e.g. the controller's policy): checked shortly after
    property bool discoverableWanted: false
    function setDiscoverable(on) {
        if (!enabled) return
        message = ""
        discoverableWanted = on
        adapter.discoverable = on
        discoverableCheck.restart()
    }
    Timer {
        id: discoverableCheck
        interval: 3000
        onTriggered: if (root.present && root.adapter.discoverable !== root.discoverableWanted) {
            root.message = Strings.t("btDiscoverableFail")
            console.warn("[bt] the adapter did not become", root.discoverableWanted ? "discoverable" : "hidden")
        }
    }

    // what kind of device it is: BlueZ's Icon property (freedesktop icon names), as a glyph and a label key
    function kind(d) {
        const i = String(d && d.icon || "")
        if (/headset|headphone/.test(i)) return { glyph: 0xf02cb, key: "btKindHeadphones" }
        if (/audio-card|speaker/.test(i)) return { glyph: 0xf04c3, key: "btKindSpeaker" }
        if (/keyboard/.test(i)) return { glyph: 0xf030c, key: "btKindKeyboard" }
        if (/mouse/.test(i)) return { glyph: 0xf037d, key: "btKindMouse" }
        if (/gaming|joystick/.test(i)) return { glyph: 0xf0297, key: "btKindGamepad" }
        if (/tablet/.test(i)) return { glyph: 0xf04f7, key: "btKindTablet" }
        if (/phone/.test(i)) return { glyph: 0xf011c, key: "btKindPhone" }
        if (/computer/.test(i)) return { glyph: 0xf0379, key: "btKindComputer" }
        if (/camera|video/.test(i)) return { glyph: 0xf0100, key: "btKindCamera" }
        if (/printer/.test(i)) return { glyph: 0xf042a, key: "btKindPrinter" }
        return { glyph: 0xf00af, key: "btKindOther" }
    }
    function glyph(d) { return Theme.g(kind(d).glyph) }

    // ── automatic reconnection (monolith-bt-reconnect, a user unit; configs/.config/systemd/user on Arch,
    //    monolith.bluetooth.autoReconnect on NixOS) ──
    // state: "active" | "inactive" | "masked" | "missing" | "" (not read yet)
    property string reconnectState: ""
    property bool reconnectBusy: false
    readonly property string reconnectUnit: "monolith-bt-reconnect.service"
    function readReconnect() {
        Jobs.run("bt", ["sh", "-c", 'systemctl --user cat "$1" >/dev/null 2>&1 || { echo missing; exit 0; }; '
                        + 'e=$(systemctl --user is-enabled "$1" 2>/dev/null); [ "$e" = masked ] && { echo masked; exit 0; }; '
                        + 'systemctl --user is-active "$1" 2>/dev/null; exit 0', "sh", reconnectUnit], { timeout: 10000 }, (ok, out) => {
            root.reconnectState = ok ? out.trim().split("\n").pop() : ""
        })
    }
    // off: disabled (Arch, a unit of the user) or masked (NixOS, a unit of the system); on: the reverse
    function setAutoReconnect(on) {
        if (reconnectBusy) return
        message = ""
        reconnectBusy = true
        const cmd = on ? 'systemctl --user unmask "$1" 2>/dev/null; systemctl --user enable --now "$1" 2>/dev/null || systemctl --user start "$1"'
                       : 'systemctl --user disable --now "$1" 2>/dev/null || systemctl --user mask --now "$1"'
        Jobs.run("bt", ["sh", "-c", cmd, "sh", reconnectUnit], { timeout: 20000 }, (ok, out, err) => {
            root.reconnectBusy = false
            if (!ok) root.message = Strings.t("btReconnectFail") + ": " + (Jobs.firstLine(err) || "systemctl")
            root.readReconnect()
        })
    }

    function fail(d) {
        if (d.pairing) d.cancelPair()
        message = Strings.t("btPairFail") + ": " + label(d) + " — " + Strings.t(agentReady ? "btPairHint" : "btNoAgent")
        target = null
        request = null
    }

    // ── agent ──
    function reply(ok, value) {
        const r = request
        if (!r) return
        request = null
        reqTimeout.stop()
        if (r.kind === "display") { if (!ok && target && target.pairing) target.cancelPair(); return }
        if (r.kind === "pin" || r.kind === "passkey") {
            agent.write((ok ? cleanPin(r.kind, value) : "") + "\n")
            if (!ok && target && target.pairing) target.cancelPair()
        } else agent.write(ok ? "yes\n" : "no\n")
    }
    // what goes to bluetoothctl's stdin is one line: a passkey is up to 6 digits, a legacy PIN up to 16 letters and
    // digits; anything else (a newline above all, which would be a second bluetoothctl command) is dropped
    function cleanPin(kind, value) {
        const s = String(value || "")
        return kind === "passkey" ? s.replace(/[^0-9]/g, "").slice(0, 6) : s.replace(/[^0-9A-Za-z]/g, "").slice(0, 16)
    }
    // bluetoothctl's prompts do not say which device asks. "Accept pairing" only comes for a pairing that the other
    // side started, so it is never answered here, whatever is being paired or connected at that moment; a service is
    // allowed by itself only when the device being connected here is the only one connected that has to ask
    // (a trusted device does not ask)
    function ownService(d, list) {
        return !!d && d.paired && !list.some(x => x !== d && x.connected && !x.trusted)
    }
    // the device a prompt is shown for: the one being paired from here, for the codes of that pairing; else unknown
    function asker(kind) {
        if (kind === "authorize" || kind === "service") return null
        if (target && op === "pair" && !target.paired) return target
        return Bluetooth.devices.values.find(x => x.pairing) || null
    }
    function ask(kind, code) {
        if (request && request.kind === kind) return            // readline redraws the same prompt
        if (kind === "service" && ownService(target, Bluetooth.devices.values)) { agent.write("yes\n"); return }
        request = { kind: kind, code: code || "", device: label(asker(kind)) }
        if (kind !== "display") reqTimeout.restart()
        if (target) watch.restart()
        if (Popups.current !== "bluetooth") Popups.toggleFocused("bluetooth")
    }
    // agent prompts wait for input without a line break, so they are matched on the unfinished tail
    function prompt(s) {
        let m
        if ((m = s.match(/Confirm passkey (\d+) \(yes\/no\)/))) ask("confirm", m[1])
        else if (/Enter PIN code:/.test(s)) ask("pin")
        else if (/Enter passkey[^:]*:/.test(s)) ask("passkey")
        else if (/Accept pairing \(yes\/no\)/.test(s)) ask("authorize")
        else if ((m = s.match(/Authorize service (\S+) \(yes\/no\)/))) ask("service", m[1])
        else return false
        return true
    }
    function line(l) {
        let m
        // "[NEW] Device <address> <name>" and the like: the name is the other side's text, not an event
        if (/\bDevice ([0-9A-F]{2}:){5}[0-9A-F]{2}\b/.test(l)) return
        if (/Agent registered/.test(l)) agent.write("default-agent\n")
        else if (/Default agent request successful/.test(l)) { agentReady = true; agentFails = 0 }
        else if (/Agent unregistered|Agent released|Waiting to connect to bluetoothd/.test(l)) agentReady = false
        else if (/Request canceled/.test(l)) { request = null; reqTimeout.stop() }
        else if ((m = l.match(/(?:^|\] )(?:Passkey|PIN code): (\w+)/))) ask("display", m[1])
        else if (/Failed to pair/.test(l) && target && !target.paired) fail(target)
    }
    function feed(data) {
        const parts = (agentBuf + data.replace(/\x1b\[[0-9;?]*[A-Za-z]/g, "")).split(/[\r\n]+/)
        agentBuf = parts.pop()
        for (const l of parts) { line(l); if (l.trim()) agentLast = l.trim() }
        if (prompt(agentBuf) || agentBuf.length > 4096) agentBuf = ""
    }

    Process {
        id: agent
        stdinEnabled: true
        // through sh: a missing script(1) / bluetoothctl still exits (127) with a readable reason
        command: ["sh", "-c", "exec script -qfec 'bluetoothctl --agent KeyboardDisplay' /dev/null"]
        stdout: SplitParser { splitMarker: ""; onRead: d => root.feed(d) }
        stderr: SplitParser { onRead: l => { if (l.trim()) root.agentLast = l.trim() } }
        onExited: code => {
            root.agentReady = false; root.request = null; root.agentBuf = ""
            // bluetoothctl exits when bluetoothd goes away: start it again, waiting longer each time it fails
            root.agentFails++
            agentRestart.interval = Math.min(300000, 5000 * Math.pow(2, root.agentFails - 1))
            console.warn("[bt] pairing agent (bluetoothctl) exited", code, root.agentLast ? "- " + root.agentLast.replace(/\d{4,}/g, "####") : "", "- restart in", agentRestart.interval / 1000, "s")
            agentRestart.restart()
        }
    }
    // MONOLITH_BT_AGENT=0: no agent (tests and harnesses run next to the shell, whose agent must stay the default)
    readonly property bool agentWanted: Quickshell.env("MONOLITH_BT_AGENT") !== "0"
    Timer { id: agentRestart; interval: 5000; onTriggered: if (root.present && root.agentWanted) agent.running = true }
    Component.onCompleted: if (present) { if (agentWanted) agent.running = true } else Qt.callLater(diagnose)
    onPresentChanged: if (present && agentWanted && !agent.running) agent.running = true
    // BlueZ gives up on an unanswered agent request after ~30 s: reject before that
    Timer { id: reqTimeout; interval: 28000; onTriggered: root.reply(false) }

    Timer { id: stopScan; interval: 60000; onTriggered: { root.wantScan = false; if (root.present) root.adapter.discovering = false } }
    // discovery dropped while still wanted: ask again (a few times) instead of making the user click
    Timer {
        id: retryScan
        interval: 500
        onTriggered: {
            if (!root.wantScan || !root.enabled || root.adapter.discovering) return
            if (++root.scanRetries > 6) {
                root.wantScan = false; stopScan.stop()
                root.message = Strings.t("btScanFail")
                console.warn("[bt] discovery did not start after", root.scanRetries - 1, "tries")
                return
            }
            root.adapter.discovering = true
            restart()
        }
    }
    Connections {
        target: root.adapter
        ignoreUnknownSignals: true
        function onDiscoveringChanged() { if (root.wantScan && !root.adapter.discovering) retryScan.restart() }
        function onEnabledChanged() { if (!root.adapter.enabled) { root.wantScan = false; stopScan.stop(); retryScan.stop() } }
    }
    // BlueZ errors are not exposed to QML: report an operation that did not finish in time
    Timer {
        id: watch
        interval: 30000
        onTriggered: {
            const d = root.target
            if (!d) return
            if (!d.connected && !d.paired) { root.fail(d); return }
            if (root.op === "disconnect" && d.connected) root.message = Strings.t("btDiscFail") + ": " + root.label(d)
            else if (root.op !== "disconnect" && !d.connected) root.message = Strings.t("btConnFail") + ": " + root.label(d)
            if (root.message) console.warn("[bt] timed out:", root.op, root.label(d), "state", BluetoothDeviceState.toString(d.state))
            root.target = null
        }
    }
    // pair() ended without a bond ("Authentication Rejected" and friends): retry once from bluetoothctl,
    // whose own agent then answers the request (covers a caller-agent mismatch and stale controller state)
    Timer {
        id: pairCheck
        interval: 1500
        onTriggered: {
            const d = root.target
            if (!d || d.paired || d.pairing) return
            if (root.retried || !root.agentReady) { root.fail(d); return }
            root.retried = true
            agent.write("pair " + d.address + "\n")
            watch.restart()
        }
    }
    // a freshly paired device is trusted and connected right away
    Connections {
        target: root.target
        ignoreUnknownSignals: true
        function onPairingChanged() { if (root.target && !root.target.pairing && !root.target.paired) pairCheck.restart() }
        function onPairedChanged() {
            const d = root.target
            if (d && d.paired) { pairCheck.stop(); root.request = null; if (!d.connected) { root.op = "connect"; root.sawBusy = false; d.trusted = true; d.connect(); watch.restart() } }
        }
        function onConnectedChanged() {
            const d = root.target
            if (d && d.connected && root.op !== "disconnect") { watch.stop(); root.target = null }
            else if (d && !d.connected && root.op === "disconnect") { watch.stop(); root.target = null }
        }
        // BlueZ finished the call: back where it started means it failed (no need to wait for `watch`)
        function onStateChanged() {
            const d = root.target
            if (!d) return
            const st = d.state
            if (st === BluetoothDeviceState.Connecting || st === BluetoothDeviceState.Disconnecting) { root.sawBusy = true; return }
            if (!root.sawBusy) return
            if (root.op === "connect" && st === BluetoothDeviceState.Disconnected && !d.connected) {
                root.message = Strings.t("btConnFail") + ": " + root.label(d)
                console.warn("[bt] connect failed:", root.label(d), d.address)
                watch.stop(); root.target = null
            } else if (root.op === "disconnect" && st === BluetoothDeviceState.Connected && d.connected) {
                root.message = Strings.t("btDiscFail") + ": " + root.label(d)
                console.warn("[bt] disconnect failed:", root.label(d), d.address)
                watch.stop(); root.target = null
            }
        }
    }
}
