import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "../core"
import "../services"
import "../components"
import "../dash/dash.js" as Dash
import "panel.js" as P

// Lock screen of the default theme on the main monitor: one glass panel over the blurred desktop:
// left, the weather and five cards that fill up like a glass (CPU, RAM, temperature, disk, network); middle, who is
// signed in and the password; right, the notifications and what is playing; bottom right, the session button.
// Colours come from the shell theme (core/Theme.qml), whatever palette is in use. The other monitors keep
// lock/LockDefault.qml (time and date).
Item {
    id: skin
    required property Item frame
    readonly property date now: frame.now
    readonly property bool en: frame.en
    readonly property var auth: frame.auth
    readonly property color accent: Theme.accent
    readonly property color failColor: Theme.p.ansi ? Theme.p.ansi[1] : "#e06c75"
    // the liquids: the accent, a step darker on each card, never too dark for the black text inside them
    function tone(t) { return Palettes.legible(Palettes.mix(Theme.p.accent, Theme.p.panel, t), "#000000", 6) }
    function focusInput() { pass.focusInput() }

    // ── motion ──
    // Locking: a glass token with an open padlock comes in over the blurring desktop, the padlock snaps shut, the token
    // opens into the panel and the content follows in one wave, led by who is signed in and the password. Everything
    // takes clicks and keys from the first frame, and the first key pressed ends the entrance at once.
    // Unlocking runs it backwards, shorter: the content leaves, the glass closes into the token, the padlock opens and
    // the desktop comes back into focus (580 ms; lock.qml releases the lock on its own timer, whatever happens here).
    // Settings > animations off: every duration is 0.
    property real token: 0      // the glass is on screen
    property real shut: 0       // the padlock: 0 open, 1 shut
    property real key: 1        // the padlock is on the glass
    property real grow: 0       // 0 token, 1 panel
    property real tWho: 0
    property real tPass: 0
    property real tLeft: 0
    property real tRight: 0
    property real out: 0
    // the clock of the five liquids: about 30 steps a second, enough for a sway this slow. An animation would redraw the
    // whole screen at the monitor's own rate (300 Hz on some) for as long as the computer stays locked
    property real tick: 0
    property bool sway: true
    Timer { interval: 33; repeat: true; running: skin.sway && Config.animations; property double t0: Date.now(); onTriggered: skin.tick = (Date.now() - t0) / 1000 }
    Component.onCompleted: { Stats.demand++; rise.start() }
    Component.onDestruction: Stats.demand--
    readonly property var snap: [0.34, 1.56, 0.64, 1, 1, 1]         // past the end and back
    readonly property var soft: [0.33, 1, 0.68, 1, 1, 1]
    readonly property var morph: [0.65, 0, 0.35, 1, 1, 1]           // slow at both ends
    component Beat: SequentialAnimation {
        id: beat
        property string what: ""
        property int wait: 0
        property int span: 440
        property real to: 1
        property var curve: Theme.easeOut       // always a bezier: setting a curve overrides any other easing type
        PauseAnimation { duration: Theme.dur(beat.wait) }
        NumberAnimation { target: skin; property: beat.what; to: beat.to; duration: Theme.dur(beat.span); easing.type: Easing.BezierSpline; easing.bezierCurve: beat.curve }
    }
    ParallelAnimation {
        id: rise
        Beat { what: "token"; span: 260 }
        Beat { what: "shut"; wait: 230; span: 170; curve: skin.snap }
        Beat { what: "key"; to: 0; wait: 430; span: 150; curve: skin.soft }
        Beat { what: "grow"; wait: 420; span: 480 }
        Beat { what: "tWho"; wait: 500; span: 480 }
        Beat { what: "tPass"; wait: 545 }
        Beat { what: "tLeft"; wait: 570 }
        Beat { what: "tRight"; wait: 605 }
    }
    ParallelAnimation {
        id: hurry               // someone is already typing
        NumberAnimation { target: skin; properties: "token,shut,grow,tWho,tPass,tLeft,tRight"; to: 1; duration: Theme.dur(140); easing.type: Easing.OutCubic }
        NumberAnimation { target: skin; property: "key"; to: 0; duration: Theme.dur(80) }
    }
    ParallelAnimation {
        id: fall
        Beat { what: "out"; wait: 40; span: 120; curve: skin.soft }
        Beat { what: "grow"; to: 0; wait: 80; span: 250; curve: skin.morph }
        Beat { what: "key"; wait: 150; span: 90; curve: skin.soft }
        Beat { what: "shut"; to: 0; wait: 320; span: 130; curve: skin.snap }
        Beat { what: "token"; to: 0; wait: 440; span: 140; curve: skin.soft }
    }
    Connections {
        target: skin.auth
        function onBufferChanged() { if (skin.auth.buffer !== "" && rise.running && !skin.auth.leaving) { rise.stop(); hurry.start() } }
        function onLeavingChanged() { if (skin.auth.leaving) { rise.stop(); hurry.stop(); skin.shut = 1; fall.start() } }
    }

    // ── disk ("/", read once) and network (the kernel's counters, every 2 s while locked) ──
    property real diskSize: 0
    property real diskUsed: 0
    Process {
        running: true
        command: ["df", "-B1", "--output=size,used", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = (text.trim().split("\n")[1] || "").trim().split(/\s+/)
                skin.diskSize = Number(f[0]) || 0; skin.diskUsed = Number(f[1]) || 0
            }
        }
    }
    property real rx: 0
    property real tx: 0
    property var last: null
    FileView {
        id: netFile
        path: "/proc/net/dev"
        onLoaded: {
            const n = P.netTotals(text()), at = Date.now(), l = skin.last
            if (l && at > l.at) { skin.rx = Math.max(0, n.rx - l.rx) * 1000 / (at - l.at); skin.tx = Math.max(0, n.tx - l.tx) * 1000 / (at - l.at) }
            skin.last = { rx: n.rx, tx: n.tx, at: at }
        }
    }
    Timer { interval: 2000; repeat: true; running: true; onTriggered: netFile.reload() }

    // the net card's button: a Wi-Fi scan where there is Wi-Fi, a connection check otherwise (its answer shows in
    // the button for a moment). The only network request of the lock screen, and only on a click
    property string netAnswer: ""
    Process {
        id: check
        command: ["nmcli", "networking", "connectivity", "check"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim()
                skin.netAnswer = s === "full" ? "Online" : s === "" ? "" : skin.en ? "No internet" : "Sem internet"
                forget.restart()
            }
        }
    }
    Timer { id: forget; interval: 3000; onTriggered: skin.netAnswer = "" }
    function scan() {
        if (Net.hasWifi && Net.wifiEnabled) { Net.scan(true); netAnswer = en ? "Scanning…" : "Buscando…"; forget.restart() }
        else if (Net.nm) { if (!check.running) check.running = true }
        else { netAnswer = Net.status === "online" ? "Online" : en ? "No internet" : "Sem internet"; forget.restart() }     // no NetworkManager to ask: what the system already knows
    }

    // ── the glass: a small round token with a padlock, which opens into the panel and closes back into it ──
    Rectangle {
        id: glass
        anchors.centerIn: parent
        width: 120 + 1100 * skin.grow; height: 120 + 457 * skin.grow
        radius: 60 - 14 * skin.grow
        opacity: skin.token; scale: 0.8 + 0.2 * skin.token
        color: Palettes.alpha(Theme.p.panel, 0.66 - 0.22 * skin.grow)
        border.width: 1; border.color: Theme.tint(0.09)
    }
    Item {
        id: seal
        anchors.centerIn: parent
        width: 44; height: 54
        visible: opacity > 0
        opacity: skin.token * skin.key; scale: glass.scale
        Shape {
            y: -8 * (1 - skin.shut)                 // open: the shackle stands up and its short leg is out of the body
            width: parent.width; height: 34
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 5; strokeColor: Theme.foreground; fillColor: "transparent"; capStyle: ShapePath.FlatCap
                startX: 10; startY: 34
                PathLine { x: 10; y: 15 }
                PathArc { x: 34; y: 15; radiusX: 12; radiusY: 12 }
                PathLine { x: 34; y: 27 }
            }
        }
        Rectangle {
            y: 23; width: 44; height: 31; radius: 8; color: Theme.foreground
            Rectangle { anchors.centerIn: parent; width: 5; height: 11; radius: 2.5; color: Theme.background }
        }
    }

    // ── the panel ──
    Item {
        id: panel
        width: 1220; height: 577
        anchors.centerIn: parent
        opacity: 1 - skin.out
        scale: 1 - 0.03 * skin.out
        // left: weather, then the cards
        Item {
            width: parent.width; height: parent.height
            opacity: skin.tLeft
            transform: Translate { x: (skin.tLeft - 1) * 28 }
            PanelWeather { x: 12; y: 13; width: 363; height: 179; now: skin.now; en: skin.en }
            LevelCard {
                x: 12; y: 205; width: 115; height: 176
                tick: skin.tick; delay: 640; icon: Theme.g(0xf035b); caption: "CPU"
                value: Stats.cpu < 0 ? "—" : Stats.cpu + "%"; level: Stats.cpu / 100
                surface: skin.tone(0.08); deep: skin.tone(0)
            }
            LevelCard {
                x: 136; y: 205; width: 115; height: 176
                tick: skin.tick; delay: 695; icon: Theme.glyph.ram; caption: "RAM"
                value: Dash.decimal(Stats.ramUsed, skin.frame.lang) + "G"; level: Stats.ramPct / 100
                surface: skin.tone(0.18); deep: skin.tone(0.1)
            }
            LevelCard {
                x: 260; y: 205; width: 115; height: 176
                tick: skin.tick; delay: 740; icon: Theme.g(0xf050f); caption: "Temp"
                value: Stats.cpuTemp < 0 ? "—" : Stats.cpuTemp + "°"; level: Stats.cpuTemp / 100
                surface: skin.tone(0.2); deep: skin.tone(0.3)
            }
            LevelCard {
                x: 12; y: 390; width: 177; height: 175
                tick: skin.tick; delay: 780; icon: Theme.g(0xf02ca); caption: skin.diskSize ? P.gib(skin.diskSize, skin.en) : "—"
                value: skin.diskSize ? Math.round(100 * skin.diskUsed / skin.diskSize) + "%" : "—"
                note: skin.diskSize ? P.gib(skin.diskUsed, skin.en) : ""
                level: skin.diskSize ? skin.diskUsed / skin.diskSize : 0
                surface: skin.tone(0.3); deep: skin.tone(0.4)
            }
            LevelCard {
                x: 198; y: 390; width: 177; height: 175
                tick: skin.tick; delay: 815; icon: Net.kind === "wifi" ? Theme.g(0xf05a9) : Net.kind === "wired" ? Theme.g(0xf0200) : Theme.g(0xf05aa)
                caption: skin.en ? "Net" : "Rede"
                level: P.netLevel(skin.rx + skin.tx)
                surface: skin.tone(0.4); deep: skin.tone(0.48)

                component Rate: Rectangle {
                    id: r
                    property string arrow: ""
                    property real v: 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 122; height: 26; radius: 13
                    color: Palettes.alpha(Palettes.mix(Theme.p.panel, Theme.p.tint, 0.09), 0.86)
                    Rectangle {
                        x: 1; y: 1; width: 24; height: 24; radius: 12; color: Theme.tint(0.09)
                        Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: r.arrow; color: Theme.grayLight; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                    }
                    Text {
                        x: 33; anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText; text: P.rate(r.v, skin.en); color: Theme.foreground
                        font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Bold
                    }
                }
                Pill {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 39; height: 30; radius: 9; pad: 11
                    action: true
                    icon: Theme.g(0xf0450)
                    text: skin.netAnswer || (Net.hasWifi && Net.wifiEnabled ? (skin.en ? "Scan" : "Buscar") : (skin.en ? "Check" : "Verificar"))
                    onActivated: skin.scan()
                }
                Rate { y: 77; arrow: Theme.g(0xf0045); v: skin.rx }
                Rate { y: 109; arrow: Theme.g(0xf005d); v: skin.tx }
            }
        }

        // middle: who, and the password
        Item {
            x: 415; width: 388; height: parent.height
            Avatar {
                visible: Settings.profileOnLock
                anchors.horizontalCenter: parent.horizontalCenter
                y: 80; width: 218; height: 218
                opacity: skin.tWho; scale: 0.92 + 0.08 * skin.tWho
                source: Profile.avatar; initial: Profile.initial
            }
            Text {
                visible: !Settings.profileOnLock        // the profile stays off the lock screen: the time instead
                anchors.horizontalCenter: parent.horizontalCenter
                y: 189 - height / 2
                opacity: skin.tWho; scale: 0.92 + 0.08 * skin.tWho
                textFormat: Text.PlainText; text: skin.frame.hours + ":" + skin.frame.minutes; color: Theme.foreground
                font.family: Theme.font; font.pixelSize: 96; font.weight: Font.Light
                Text {
                    anchors { left: parent.right; leftMargin: 6; baseline: parent.baseline }
                    textFormat: Text.PlainText; text: skin.frame.half; color: Theme.grayLight
                    font.family: Theme.font; font.pixelSize: 20
                }
            }
            Item {
                width: parent.width; height: parent.height
                opacity: skin.tPass
                transform: Translate { y: (1 - skin.tPass) * 16 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 353
                    spacing: 10
                    Pill { visible: Settings.profileOnLock; height: 38; pad: 17; size: 13; maxText: 130; icon: Theme.g(0xf0009); text: Profile.name }
                    Pill {
                        height: 38; pad: 17; size: 13; maxText: Settings.profileOnLock ? 190 : 330
                        ink: skin.auth.fail ? skin.failColor : Theme.foreground
                        text: skin.auth.busy ? (skin.en ? "Checking…" : "Verificando…")
                        : skin.auth.fail ? (skin.auth.note || (skin.en ? "Wrong password" : "Senha incorreta"))
                        : pass.caps ? (skin.en ? "Caps Lock is on" : "Caps Lock ativado")
                        : (skin.en ? "Enter password" : "Digite a senha")
                    }
                }
                PanelField { id: pass; y: 405; width: parent.width; auth: skin.auth; accent: skin.accent; failColor: skin.failColor }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 463
                    spacing: 10
                    Pill {
                        visible: pass.layout !== ""
                        action: pass.multiLayout
                        icon: Theme.g(0xf030c); text: pass.layout
                        onActivated: { pass.nextLayout(); pass.focusInput() }
                    }
                    Pill { visible: Settings.profileOnLock; icon: Theme.g(0xf0954); text: skin.clock }     // else it is the large time above
                    Pill {
                        visible: Battery.present
                        icon: Battery.charging || Battery.onAc ? Theme.g(0xf0084) : Theme.g(0xf0079)
                        text: Math.round(Battery.pct) + "%"
                    }
                }
            }
        }

        // right: notifications and media
        Item {
            width: parent.width; height: parent.height
            opacity: skin.tRight
            transform: Translate { x: (1 - skin.tRight) * 28 }
            NotifList { x: 845; y: 13; width: 362; height: media.visible ? 444 : 551; now: skin.now; en: skin.en; accent: skin.accent }
            PanelMedia { id: media; visible: Settings.lockMedia; x: 845; y: 470; width: 362; height: 95; en: skin.en; accent: skin.accent }
        }
    }
    readonly property string clock: frame.hours + ":" + frame.minutes + (frame.half ? " " + frame.half : "")

    // ── session: the button opens the three actions beside it ──
    property bool session: false
    Row {
        anchors { right: power.left; rightMargin: 12; top: power.top; topMargin: -14 }
        visible: opacity > 0
        opacity: skin.session ? 1 - skin.out : 0
        Behavior on opacity { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
        transform: Translate { x: skin.session ? 0 : 12; Behavior on x { NumberAnimation { duration: Theme.dur(200); easing.type: Easing.OutCubic } } }
        enabled: skin.session
        spacing: 4
        PowerButton { icon: Theme.glyph.sleep; label: skin.en ? "Sleep" : "Suspender"; onActivated: Quickshell.execDetached(Config.sleepCommand.concat(["suspend"])) }
        PowerButton { icon: Theme.glyph.reboot; label: skin.en ? "Restart" : "Reiniciar"; confirm: true; onActivated: Quickshell.execDetached(["systemctl", "reboot"]) }
        PowerButton { icon: Theme.glyph.power; label: skin.en ? "Power off" : "Desligar"; confirm: true; onActivated: Quickshell.execDetached(["systemctl", "poweroff"]) }
    }
    Rectangle {
        id: power
        anchors { right: parent.right; rightMargin: 18; bottom: parent.bottom; bottomMargin: 15 }
        width: 48; height: 48; radius: 24
        opacity: skin.tRight * (1 - skin.out)
        color: powerMouse.containsMouse || skin.session ? Palettes.alpha(Palettes.mix(Theme.p.panel, Theme.p.tint, 0.13), 0.85) : Palettes.alpha(Palettes.mix(Theme.p.panel, Theme.p.tint, 0.04), 0.7)
        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
        scale: powerMouse.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: Theme.dur(130); easing.type: Easing.OutCubic } }
        Text {
            anchors.centerIn: parent
            rotation: skin.session ? 90 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } }
            textFormat: Text.PlainText; text: skin.session ? Theme.g(0xf0156) : Theme.g(0xf0425); color: Theme.grayLight
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
        }
        MouseArea { id: powerMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: skin.session = !skin.session }
    }
}
