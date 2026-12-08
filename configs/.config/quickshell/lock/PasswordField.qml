import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../components"
import "../dash"

// Password field of the lock screen. The text goes to `auth.buffer` (lock.qml) and Enter submits it to PAM.
// States: empty (placeholder), typing (one dot / LED per character), checking, wrong (red: the theme's alert),
// Caps Lock on (a notice under the field, read from Hyprland's keyboard state). Nothing theme: a pill with a
// row of LEDs; default theme: the lock's square field with round dots.
Item {
    id: f
    required property QtObject auth
    readonly property bool en: Settings.language === "en"
    readonly property color failColor: Theme.nothing ? Nothing.alert : (Theme.p.ansi ? Theme.p.ansi[1] : "#e06c75")
    readonly property color capsColor: Theme.nothing ? Theme.white : (Theme.p.ansi ? Theme.p.ansi[3] : "#e5c07b")
    property bool caps: false
    property string layout: ""          // keymap of the main keyboard, shown when it has more than one
    property bool multiLayout: false
    width: 380; height: 52 + 26
    function focusInput() { input.forceActiveFocus() }

    // keyboard state: Caps Lock and the layout of the main keyboard
    Process {
        id: kb
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const k = JSON.parse(text).keyboards || []
                    const m = k.find(x => x.main) || k[0]
                    if (!m) return
                    f.caps = !!m.capsLock
                    f.layout = String(m.active_keymap || "").slice(0, 2).toLowerCase()
                    f.multiLayout = String(m.layout || "").indexOf(",") >= 0
                } catch (e) {}
            }
        }
    }
    function readKeyboard() { if (!kb.running) kb.running = true }
    Component.onCompleted: readKeyboard()

    Rectangle {
        id: box
        width: parent.width; height: 52
        radius: Theme.nothing ? height / 2 : 14
        color: Theme.nothing ? Palettes.alpha("#000000", 0.55) : Palettes.alpha(Theme.p.panel, 0.15)
        border.width: 1
        border.color: f.auth.fail ? f.failColor : input.activeFocus && input.text !== "" ? (Theme.nothing ? Palettes.alpha("#ffffff", 0.45) : Theme.grayLight)
            : (Theme.nothing ? Palettes.alpha("#ffffff", 0.22) : Palettes.alpha(Theme.p.line, 0.25))
        Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }

        // shake on a wrong password
        property real shake: 0
        transform: Translate { x: box.shake }
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: box; property: "shake"; to: -10; duration: Theme.dur(50) }
            NumberAnimation { target: box; property: "shake"; to: 8; duration: Theme.dur(70) }
            NumberAnimation { target: box; property: "shake"; to: -5; duration: Theme.dur(70) }
            NumberAnimation { target: box; property: "shake"; to: 0; duration: Theme.dur(60) }
        }
        Connections { target: f.auth; function onAttemptChanged() { shakeAnim.restart() } }

        TextInput {
            id: input
            anchors.fill: parent
            opacity: 0                   // the dots below show it
            focus: true
            echoMode: TextInput.Password
            readOnly: f.auth.busy || f.auth.leaving     // not `enabled: false`: a disabled item loses the keyboard focus for good
            onTextChanged: { f.auth.buffer = text; if (text !== "") f.auth.fail = false }
            onAccepted: f.auth.submit()      // the text stays (dots) while PAM checks it; LockAuth clears it
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) { text = ""; f.auth.fail = false }
                f.readKeyboard()
            }
            Connections { target: f.auth; function onBufferChanged() { if (f.auth.buffer === "" && input.text !== "") input.text = "" } }
        }

        // placeholder / state text
        Caption {
            anchors { left: parent.left; leftMargin: Theme.nothing ? 24 : 18; verticalCenter: parent.verticalCenter }
            visible: input.text === ""
            text: f.auth.busy ? (f.en ? "Checking…" : "Verificando…")
                : f.auth.fail ? (f.auth.note || (f.en ? "Wrong password" : "Senha incorreta"))
                : (f.en ? "Password" : "Senha")
            color: f.auth.fail ? f.failColor : f.auth.busy ? Theme.grayLight : Theme.grayMid
            font.pixelSize: 12
            width: parent.width - 80
        }
        // one dot per character (at most what fits)
        Row {
            anchors { left: parent.left; leftMargin: Theme.nothing ? 24 : 18; verticalCenter: parent.verticalCenter }
            spacing: Theme.nothing ? 6 : 8
            Repeater {
                model: Math.min(input.text.length, 24)
                delegate: Item {
                    width: Theme.nothing ? 8 : 9; height: width
                    Led { visible: Theme.nothing; anchors.fill: parent; lit: true; litColor: f.auth.busy ? Theme.grayMid : Theme.white }
                    Rectangle { visible: !Theme.nothing; anchors.fill: parent; radius: width / 2; color: f.auth.busy ? Theme.grayMid : Theme.foreground }
                }
            }
        }
        // keyboard layout (only with several), click to switch
        Caption {
            anchors { right: parent.right; rightMargin: Theme.nothing ? 22 : 16; verticalCenter: parent.verticalCenter }
            visible: f.multiLayout && f.layout !== ""
            text: f.layout
            font.letterSpacing: 1
            MouseArea {
                anchors.fill: parent; anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: { Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]); kbSoon.restart() }
            }
        }
        Timer { id: kbSoon; interval: 150; onTriggered: f.readKeyboard() }
    }
    Caption {
        anchors { left: box.left; leftMargin: Theme.nothing ? 24 : 2; top: box.bottom; topMargin: 10 }
        visible: f.caps
        text: f.en ? "Caps Lock is on" : "Caps Lock ativado"
        color: f.capsColor
        font.pixelSize: 10
    }
}
