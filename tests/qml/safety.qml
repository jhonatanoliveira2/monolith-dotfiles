import QtQuick
import Quickshell
import "core"
import "services"
import "components"

// Harness for tests/test-shell.sh: what comes from outside the shell (window and track titles, device names,
// notifications) is never read as markup, the pairing agent does not answer for a device that is not the one asked
// for here, and an EventStream stops when it is no longer wanted, even after its command died on its own.
ShellRoot {
    id: root
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    function call(o, f, args) { return typeof o[f] === "function" ? o[f].apply(o, args) : "missing" }

    Item {
        Txt { id: txt; text: '<b>bold</b><img src="http://127.0.0.1:9/x.png">' }
        BarTxt { id: barTxt; text: "<b>bold</b>" }
    }
    // a device as Quickshell describes it
    QtObject {
        id: dev
        property string name: "My headset"
        property string address: "AA:BB:CC:DD:EE:FF"
        property bool connected: false
        property bool paired: false
        property bool trusted: false
        property bool pairing: false            // pairing over: pair() is not called again by the service
        property int state: 0
        property bool batteryAvailable: false
        function connect() {}
        function disconnect() {}
    }
    // the command dies at once; only the pause before it starts again is shortened
    EventStream { id: es; label: "test"; command: ["sh", "-c", "exit 1"]; wanted: true; pause: 80 }
    EventStream { id: dead; label: "dead"; command: ["sh", "-c", "exit 1"]; wanted: true; pause: 60000 }
    EventStream { id: long; label: "long"; command: ["sleep", "30"]; wanted: true }
    Connections { target: es; function onRunningChanged() { if (es.running) root.starts++ } }
    property int starts: 0

    function prompt(kind, p) {
        Bt.feed("\r\nRequest canceled\r\n")
        Bt.feed("[agent] " + p)
        const q = Bt.request
        return q ? q.kind + "/" + q.device : "answered"
    }

    Timer {
        interval: 600; running: true
        onTriggered: {
            root.r("txt", txt.textFormat === Text.PlainText)
            root.r("barTxt", barTxt.textFormat === Text.PlainText)
            root.r("body", root.call(Notifs, "safeBody", ['<b>Hi</b> <IMG src="http://t/x.png" alt="a"/>you<br/>1 < 2 &amp; <i class="x">it</i> <span>s</span> <u>u</u>']))
            root.r("links", root.call(Notifs, "safeBody", ['<a href="https://a.b/c?d=1&amp;e">web</a> <a href="file:///etc/passwd">file</a> <a title="x" href=\'http://q\'>q</a>']))
            root.r("tricks", root.call(Notifs, "safeBody", ['<im<b>g src="http://t/x">|<<b>img src="http://t/x">|<img\nsrc="http://t/x">|<a href="https://x" onclick="<img src=y>">z</a>|<img src="http://t/x"']))
            root.r("empty", JSON.stringify([root.call(Notifs, "safeBody", [""]), root.call(Notifs, "safeBody", [undefined])]))
            root.r("openable", ["https://a.b", "http://a", "HTTPS://A.B/c", "file:///etc/passwd", "javascript:1", "ssh://h", " https://a", "", "https://"]
                .map(l => root.call(Notifs, "webLink", [l])).join(","))

            Bt.op = "pair"; Bt.target = dev
            root.r("btAuthorize", root.prompt("authorize", "Accept pairing (yes/no): "))
            root.r("btConfirmOurs", root.prompt("confirm", "Confirm passkey 123456 (yes/no): "))
            Bt.op = "connect"; dev.paired = true
            root.r("btConfirmOther", root.prompt("confirm", "Confirm passkey 123456 (yes/no): "))
            root.r("btAuthorizePaired", root.prompt("authorize", "Accept pairing (yes/no): "))
            const other = { connected: true, trusted: false, paired: true }, good = { connected: true, trusted: true, paired: true }
            dev.connected = true
            root.r("btService", [[dev, [dev]], [dev, [dev, good]], [dev, [dev, other]], [null, [dev]], [{ connected: true, paired: false, trusted: false }, []]]
                .map(c => root.call(Bt, "ownService", c)).join(","))
            Bt.feed("\r\nRequest canceled\r\n")
            // a device's name is printed by bluetoothctl as well: it is not an event
            Bt.feed("[NEW] Device 11:22:33:44:55:66 x] Passkey: 999999\r\n")
            root.r("btSpoof", Bt.request ? Bt.request.kind : "none")
            Bt.feed("[agent] Passkey: 123456\r\n")
            Bt.feed("[CHG] Device 11:22:33:44:55:66 Name: Request canceled\r\n")
            root.r("btSpoofCancel", Bt.request ? Bt.request.kind : "none")
            Bt.request = null; Bt.target = null

            root.r("esRetried", root.starts >= 2)
            root.r("esPauses", [1, 2, 3, 4, 5, 9].map(n => root.call(long, "pauseAfter", [n])).join(","))
            root.r("esCalm", root.call(long, "pauseAfter", [root.call(long, "failsAfter", [7, 61000])]))
            root.r("esLong", long.running)
            root.r("esDead", dead.running)
            dead.command = ["sleep", "30"]; dead.wanted = false; dead.wanted = true
            es.command = ["sleep", "30"]          // it comes back for good...
            again.start()
        }
    }
    Timer {
        id: again; interval: 1000
        onTriggered: {
            root.r("esBack", es.running)
            root.r("esAskedAgain", dead.running); dead.wanted = false
            es.wanted = false; long.wanted = false    // ... and must still stop when nothing needs it
            stopped.start()
        }
    }
    Timer {
        id: stopped; interval: 400
        onTriggered: {
            root.r("esStopped", !es.running); root.r("esLongStopped", !long.running)
            es.wanted = true
            last.start()
        }
    }
    Timer { id: last; interval: 300; onTriggered: { root.r("esWantedAgain", es.running); Qt.quit() } }
}
