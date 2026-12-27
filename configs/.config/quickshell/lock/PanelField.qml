import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Password field of the panel lock screen: a pill with a padlock, one square per character in the middle and a
// round button that submits. The rules are PasswordField.qml's: the text goes to `auth.buffer`, Enter (or the
// button) hands it to PAM, Escape clears it, and a wrong password shakes the field and paints it red.
// Motion: each square pops in as its key is pressed (typing never waits for it), a pulse runs along the squares while
// PAM checks, and an accepted password opens the padlock.
Item {
    id: f
    required property QtObject auth
    property color accent: Theme.accent
    property color failColor: Theme.p.ansi ? Theme.p.ansi[1] : "#e06c75"
    property bool caps: false
    property string layout: ""          // keymap of the main keyboard, two letters
    property bool multiLayout: false
    implicitWidth: 388; implicitHeight: 46
    function focusInput() { input.forceActiveFocus() }
    function nextLayout() { Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]); kbSoon.restart() }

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
                    f.layout = String(m.active_keymap || "").slice(0, 2).toUpperCase()
                    f.multiLayout = String(m.layout || "").indexOf(",") >= 0
                } catch (e) { console.warn("[lock] keyboard state:", String(e)) }
            }
        }
    }
    function readKeyboard() { if (!kb.running) kb.running = true }
    Component.onCompleted: readKeyboard()
    Timer { id: kbSoon; interval: 150; onTriggered: f.readKeyboard() }

    Rectangle {
        id: box
        anchors.fill: parent
        radius: height / 2
        color: Palettes.alpha(Palettes.mix(Theme.p.panel, Theme.p.tint, 0.09), 0.86)
        border.width: 1
        border.color: f.auth.fail ? f.failColor : "transparent"
        Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }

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
            opacity: 0                   // the squares below show it
            focus: true
            echoMode: TextInput.Password
            readOnly: f.auth.busy || f.auth.leaving     // not `enabled: false`: a disabled item loses the keyboard focus for good
            onTextChanged: { f.auth.buffer = text; if (text !== "") f.auth.fail = false }
            onAccepted: f.auth.submit()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) { text = ""; f.auth.fail = false }
                f.readKeyboard()
            }
            Connections { target: f.auth; function onBufferChanged() { if (f.auth.buffer === "" && input.text !== "") input.text = "" } }
        }

        Rectangle {
            anchors { left: parent.left; leftMargin: 5; verticalCenter: parent.verticalCenter }
            width: 36; height: 36; radius: 18
            color: Theme.tint(0.05)
            Text {
                id: padlock
                anchors.centerIn: parent
                textFormat: Text.PlainText; text: Theme.g(f.auth.leaving ? 0xf0fc6 : 0xf033e)       // padlock, open once accepted
                onTextChanged: opened.restart()
                NumberAnimation { id: opened; target: padlock; property: "scale"; from: 0.8; to: 1; duration: Theme.dur(180); easing.type: Easing.OutBack }
                color: f.auth.fail ? f.failColor : Theme.foreground
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 18
            }
        }
        // one square per character (at most what fits)
        Row {
            id: squares
            x: (box.width - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Behavior on x { enabled: cells.count > 1; NumberAnimation { duration: Theme.dur(110); easing.type: Easing.OutCubic } }
            Repeater {
                id: cells
                // by index, not a number: a number makes every square again on each key
                model: ScriptModel { values: Array.from({ length: Math.min(input.text.length, 16) }, (_, i) => i) }
                delegate: Rectangle {
                    id: cell
                    required property int index
                    width: 14; height: 14; radius: 4; color: Theme.foreground
                    NumberAnimation on scale { from: 0.6; to: 1; duration: Theme.dur(110); easing.type: Easing.OutCubic }
                    SequentialAnimation {
                        running: f.auth.busy && Config.animations
                        onStopped: cell.opacity = 1
                        PauseAnimation { duration: Math.max(0, cell.index) * 60 }
                        SequentialAnimation {
                            loops: Animation.Infinite       // only while PAM checks
                            NumberAnimation { target: cell; property: "opacity"; to: 0.35; duration: 320; easing.type: Easing.InOutSine }
                            NumberAnimation { target: cell; property: "opacity"; to: 1; duration: 320; easing.type: Easing.InOutSine }
                            PauseAnimation { duration: 200 }
                        }
                    }
                }
            }
        }
        Rectangle {
            id: go
            anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
            width: 36; height: 36; radius: 18
            color: goMouse.containsMouse ? Qt.lighter(f.accent, 1.06) : f.accent
            opacity: f.auth.busy ? 0.5 : 1
            scale: goMouse.pressed ? 0.94 : 1
            Behavior on scale { NumberAnimation { duration: Theme.dur(130); easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Theme.dur(140) } }
            Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText; text: Theme.g(f.auth.leaving ? 0xf012c : 0xf0142)       // chevron, a tick once accepted
                color: Theme.onAccent
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
            }
            MouseArea { id: goMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { f.auth.submit(); f.focusInput() } }
        }
    }
}
