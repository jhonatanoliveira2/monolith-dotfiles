import QtQuick
import Quickshell
import "core"
import "services"
import "settings"

// Harness for tests/test-shell.sh: the native network / Bluetooth management and the authentication dialog,
// without NetworkManager, BlueZ or polkit (Qt "offscreen" platform, no system bus):
//   - Settings > Network and Settings > Bluetooth are built in a window, so a QML error in either shows in the log
//   - Net's nmcli parsers read sample output (escaped colons, a wired profile, a profile without a password)
//   - Bt.kind() maps BlueZ icon names to a device type
//   - both skins of the polkit dialog (default, Nothing) are shown with a stand-in flow, then asked to leave:
//     each must report `exited` once its animation ends (the agent's window waits for it)
ShellRoot {
    id: root

    FloatingWindow {
        id: win
        visible: true
        implicitWidth: 900; implicitHeight: 1400
        color: "black"
        Column {
            width: 860; x: 20; y: 20
            spacing: 20
            PageNetwork { id: pnet; width: parent.width }
            PageBluetooth { id: pbt; width: parent.width }
        }
    }

    // what AuthWindow gives its skin
    QtObject {
        id: flow
        property bool live: true
        property bool leaving: false
        property string message: "Authentication is needed to run `/usr/bin/true' as the super user"
        property string actionId: "org.freedesktop.policykit.exec"
        property string prompt: "Password"
        property bool masked: true
        property bool waiting: true
        property bool busy: false
        property string note: ""
        property bool noteError: false
        property int fails: 0
        property bool succeeded: false
        property bool canChoose: false
        property string identity: "user"
        property string text: ""
        property bool en: true
        function submit() {}
        function cancel() {}
        function nextIdentity() {}
        function focusInput() {}
    }
    property int exitedDefault: 0
    property int exitedNothing: 0
    FloatingWindow {
        visible: true
        implicitWidth: 960; implicitHeight: 420
        color: "transparent"
        Row {
            Loader { id: skinA; source: "polkit/SkinDefault.qml"; onLoaded: item.d = flow }
            Loader { id: skinB; source: "polkit/SkinNothing.qml"; onLoaded: item.d = flow }
        }
        Connections { target: skinA.item; function onExited() { root.exitedDefault++ } }
        Connections { target: skinB.item; function onExited() { root.exitedNothing++ } }
    }

    // the dialog the agent's window holds (AuthDialog: the layer-shell window has no offscreen backend), given a
    // stand-in AuthFlow that ends while it is up (the caller went away: the agent's flow turns null before the
    // dialog has played its exit); it must keep the last message and read nothing from the null flow
    QtObject {
        id: standIn
        property string message: "Authentication is needed to run `/usr/bin/id' as the super user"
        property string actionId: "org.freedesktop.policykit.exec"
        property string inputPrompt: "Password: "
        property bool responseVisible: false
        property bool isResponseRequired: true
        property bool isCompleted: false
        property string supplementaryMessage: ""
        property bool supplementaryIsError: false
        property var identities: []
        property var selectedIdentity: null
        signal authenticationFailed()
        signal authenticationSucceeded()
        signal authenticationRequestCancelled()
        function submit(value) {}
        function cancelAuthenticationRequest() {}
    }
    property var authFlow: standIn
    property bool authLeaving: false
    Loader {
        id: authWin
        Component.onCompleted: setSource("polkit/AuthDialog.qml", { flow: Qt.binding(() => root.authFlow),
                                                                    leaving: Qt.binding(() => root.authLeaving) })
    }

    readonly property string profiles: [
        "\u001elist",
        "Casa\\: 5G:11111111-aaaa:802-11-wireless:yes:10:yes:1700000000",
        "@weird:44444444-dddd:802-11-wireless:no:0:no:1600000000",
        "Wired connection 1:22222222-bbbb:802-3-ethernet:yes:0:no:0",
        "Cafe:33333333-cccc:802-11-wireless:no:-5:no:1690000000",
        "\u001essid 11111111-aaaa",
        "Casa\\: 5G",
        "wpa-psk",
        "\u001essid 33333333-cccc",
        "Cafe",
        ""
    ].join("\n")
    readonly property string wifiList: [
        " :11\\:22\\:33\\:44\\:55\\:66:Other:1:2412 MHz:130 Mbit/s:40:WPA2",
        "*:AA\\:BB\\:CC\\:DD\\:EE\\:FF:Casa\\: 5G:36:5180 MHz:540 Mbit/s:78:WPA2 WPA3"
    ].join("\n")

    Timer {
        interval: 900; running: true
        onTriggered: {
            const p = Net.parseProfiles(root.profiles)
            console.log("RESULT profiles=" + p.length + " " + p.map(s => [s.ssid, s.uuid, s.autoconnect, s.priority, s.active, s.keyMgmt || "-"].join("|")).join(" ; "))
            const d = Net.parseDetails(root.wifiList)
            console.log("RESULT details=" + [d.bssid, d.ssid, d.chan, d.freq, d.rate, d.signal, d.security].join("|"))
            console.log("RESULT detailsNone=" + JSON.stringify(Net.parseDetails(" :x:y:1:2412 MHz:1:2:WPA2")))
            const icons = ["audio-headset", "audio-headphones", "audio-card", "input-keyboard", "input-mouse", "input-gaming",
                           "phone", "computer", "camera-video", "printer", ""]
            // a saved network's password (fake nmcli from tests/test-shell.sh logs what it gets): changed in place
            Net.changeSavedPassword("ok-uuid", "new pass:1\\x")
            Net.changeSavedPassword("bad-uuid", "wrongpass9")
            console.log("RESULT pskValid=" + ["12345678", "1234567", " lead1234", "tail1234 ", "a\nb12345678", "x".repeat(64),
                                              "A".repeat(63), "0123456789abcdef".repeat(4)].map(p => Net.validPsk(p) ? 1 : 0).join(""))
            Net.showPsk("slow-uuid")
            Net.hidePsk()
            console.log("RESULT pins=" + [Bt.cleanPin("passkey", "12 34\n56x7"), Bt.cleanPin("pin", "ab\r\nremove 00:11\n"),
                                          Bt.cleanPin("pin", "0123456789abcdefXYZ")].join("|"))
            console.log("RESULT kinds=" + icons.map(i => Bt.kind({ icon: i }).key.replace("btKind", "")).join(","))
            console.log("RESULT pages=" + (pnet.height > 0) + "/" + (pbt.height > 0))
            console.log("RESULT skins=" + (skinA.status === Loader.Ready) + "/" + (skinB.status === Loader.Ready))
            flow.leaving = true
            console.log("RESULT authUp=" + (authWin.status === Loader.Ready) + "/" + (authWin.item ? authWin.item.waiting : "-"))
            const std = authWin.item.prompt === Strings.t("password")
            standIn.inputPrompt = "Verification code: "
            console.log("RESULT authPrompt=" + std + "/" + authWin.item.prompt)
            standIn.isResponseRequired = false
            standIn.isResponseRequired = true
            root.authFlow = null
            root.authLeaving = true
            console.log("RESULT authEnded=" + authWin.item.live + "/" + authWin.item.waiting + "/" + (authWin.item.message.indexOf("/usr/bin/id") > 0))
            done.start()
        }
    }
    Timer {
        id: done; interval: 900
        onTriggered: {
            console.log("RESULT exited=" + root.exitedDefault + "/" + root.exitedNothing)
            console.log("RESULT pskStale=" + JSON.stringify(Net.psk) + "/" + Net.pskFor)
            Qt.quit()
        }
    }
}
