import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../core"
import "../services"
import "../components"
import "../dash"
import "../dash/dash.js" as Dash

// Content of one lock surface (lock/LockSurface.qml), also loaded alone by the tests. On the main monitor
// (`primary`) the whole dashboard:
//   left   - clock, date with the week, greeting with the profile name, notifications + weather, password;
//   right  - weather, today, CPU/GPU gauge, now playing (hidden when nothing plays), system;
//   bottom right - suspend, reboot, power off (the last two ask for a second click).
// On the other monitors the clock and the date only. Drawn for 1920 x 1080 and scaled to the screen.
// One structure and one set of shapes for both themes (the reference dashboard's: round weather and gauge, rounded
// cards, a large clock, a faint dot grid); only the look changes: Nothing - the reference's background, black with
// white dots and a halftone corner (no screenshot: lock.sh takes none, for privacy), near-black cards, Doto;
// default - the blurred screenshot lock.sh takes before locking with an even grid in the theme's foreground, the
// theme's panel and font.
Rectangle {
    id: surf
    required property QtObject auth
    property string screenName: ""
    property bool primary: true
    property string shot: ""                // the screenshot behind the default theme ("" = none)
    readonly property string lang: Settings.language
    readonly property bool en: lang === "en"
    color: Theme.nothing ? "#000000" : Theme.background

    property date now: new Date()
    Timer { interval: 1000; repeat: true; running: true; onTriggered: surf.now = new Date() }
    property bool blink: true
    Timer { interval: 500; repeat: true; running: true; onTriggered: surf.blink = !surf.blink }
    // the clock's font: Doto whenever it is there (the Nothing theme installs it), else the theme's own
    readonly property string dotFamily: Theme.nothing && Nothing.hasDot ? Nothing.fontDot : "Doto"
    readonly property bool dot: (Theme.nothing && Nothing.hasDot) || Qt.fontFamilies().indexOf("Doto") >= 0
    // the clock's size: as large as the reference, smaller when it would reach the cards (narrow screens, a wide
    // fallback font)
    readonly property real clockBase: dot ? 232 : 290
    readonly property real clockRoom: primary ? stage.width - 104 - 734 - 70 - 150 : stage.width - 100
    readonly property real clockSize: Math.floor(clockBase * Math.min(1, clockRoom / Math.max(1, clockM.advanceWidth + (dot ? 0 : -40))))
    TextMetrics {
        id: clockM
        font.family: surf.dot ? surf.dotFamily : Theme.font
        font.pixelSize: surf.clockBase
        font.weight: surf.dot ? Font.Black : Font.DemiBold
        text: "88:88"
    }

    // ── background ──
    Image {
        id: shotImg
        anchors.fill: parent
        visible: false
        source: Theme.nothing || !surf.shot ? "" : "file://" + surf.shot
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
    }
    MultiEffect {
        visible: !Theme.nothing && shotImg.status === Image.Ready
        anchors.fill: parent
        source: shotImg
        blurEnabled: true; blurMax: 64; blur: 1
        brightness: -0.18
    }
    // the dot grid in both themes (it hides itself outside Nothing elsewhere); the halftone corner of the reference
    // in Nothing only (the default theme keeps its dots even, the user's choice)
    DotGrid { visible: true; anchors.fill: parent; pitch: 32; dot: 2.2; color: Theme.nothing ? Theme.white : Theme.foreground; strength: Theme.nothing ? 0.16 : 0.2 }
    Halftone {
        visible: Theme.nothing && surf.primary
        anchors { right: parent.right; bottom: parent.bottom }
        width: Math.round(parent.width * 0.42); height: Math.round(parent.height * 0.62)
        strength: 0.2
    }

    // ── content, drawn for 1920 x 1080 ──
    readonly property real k: Math.max(0.4, Math.min(width / 1920, height / 1080))
    Item {
        id: stage
        width: surf.width / surf.k; height: surf.height / surf.k
        scale: surf.k; transformOrigin: Item.TopLeft
        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: Theme.dur(260); easing.type: Easing.OutCubic } }
        Connections { target: surf.auth; function onLeavingChanged() { if (surf.auth.leaving) stage.opacity = 0 } }

        // clock + date (every monitor)
        Column {
            id: left
            x: surf.primary ? 150 : (parent.width - width) / 2
            y: surf.primary ? 118 : (parent.height - height) / 2
            spacing: 0
            // HH:MM in Doto (the Nothing theme's dot-matrix font; in the default theme too when it is installed)
            // with the colon blinking every half second, as on the glyph lock screen
            Row {
                id: clock
                // x, not a conditional anchor: `primary` turns true only once the surface knows its monitor, and an
                // anchor set meanwhile would leave the clock off its place when it is unset
                x: surf.primary ? (surf.dot ? -10 : -14) : (parent.width - width) / 2
                height: Math.round((surf.dot ? 230 : 250) * surf.clockSize / surf.clockBase)
                component Digits: Text {
                    color: Theme.white
                    font.family: surf.dot ? surf.dotFamily : Theme.font
                    font.pixelSize: surf.clockSize
                    font.weight: surf.dot ? Font.Black : Font.DemiBold
                    font.letterSpacing: surf.dot ? 0 : -8
                    font.variableAxes: ({ "ROND": Nothing.ledShape === "square" ? 0 : 100 })   // Doto's dots: the LED shape
                    anchors.verticalCenter: parent.verticalCenter
                }
                Digits { text: Qt.formatTime(surf.now, Settings.clock24 === false ? "h" : "HH") }
                Digits { text: ":"; opacity: surf.blink ? 1 : 0.2 }
                Digits { text: Qt.formatTime(surf.now, "mm") }
            }
            Caption {
                x: surf.primary ? 0 : (parent.width - width) / 2
                text: Dash.dateLine(surf.now, surf.lang)
                color: Theme.grayLight
                font.pixelSize: 15
                font.capitalization: Font.AllUppercase      // the reference's spaced capitals, in both themes
                font.letterSpacing: 4
                topPadding: Theme.nothing ? 30 : 18
            }

            // ── main monitor only ──
            Item { visible: surf.primary; width: 1; height: 84 }
            Text {
                visible: surf.primary
                // "Good morning," + the name, or "Good morning." when the profile is not to be shown on the lock
                text: Settings.profileOnLock ? Dash.greeting(surf.now.getHours(), surf.lang)
                    : Dash.greeting(surf.now.getHours(), surf.lang).replace(/,$/, ".")
                color: Theme.white
                font.family: Theme.fontSans; font.pixelSize: Theme.nothing ? 60 : 54
                font.weight: Font.Light
            }
            Text {
                visible: surf.primary && Settings.profileOnLock
                text: Profile.name + "."
                color: Theme.grayMid
                font.family: Theme.fontSans; font.pixelSize: Theme.nothing ? 60 : 54
                font.weight: Font.Light
                width: 820; elide: Text.ElideRight
            }
            Item { visible: surf.primary; width: 1; height: 16 }
            Row {
                visible: surf.primary && (notifs.known || weather.has)
                spacing: 26
                Row {
                    visible: notifs.known
                    spacing: 9
                    Text { text: Settings.dnd ? Theme.glyph.bellOff : Theme.glyph.bell; color: Theme.grayLight; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                    Caption { text: Dash.notifText(notifs.count, surf.lang); color: Theme.grayLight; anchors.verticalCenter: parent.verticalCenter }
                }
                Row {
                    visible: weather.has
                    spacing: 9
                    Text { text: Weather.glyph; color: Theme.grayLight; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                    Caption { text: Weather.temp + "° " + Weather.desc; color: Theme.grayLight; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Item { visible: surf.primary; width: 1; height: 30 }
            PasswordField {
                id: pass
                auth: surf.auth
                visible: surf.primary
            }
        }

        // ── widgets (main monitor) ──
        Column {
            visible: surf.primary
            anchors { right: parent.right; rightMargin: 104; top: parent.top; topMargin: 132 }
            spacing: 22
            Row {
                spacing: 22
                WeatherCard { id: weather; width: 230; height: 230 }
                CalendarCard { width: 230; height: 230 }
                GaugeCard { width: 230; height: 230 }
            }
            MediaCard { id: media; width: 482; height: 230; visible: active }
            SystemCard { width: 734; height: 230 }
        }

        // ── session (main monitor) ──
        Row {
            visible: surf.primary
            anchors { right: parent.right; bottom: parent.bottom; rightMargin: 96; bottomMargin: 54 }
            spacing: 14
            PowerButton { icon: Theme.glyph.sleep; label: surf.en ? "Sleep" : "Suspender"; onActivated: Quickshell.execDetached(["systemctl", "suspend"]) }
            PowerButton { icon: Theme.glyph.reboot; label: surf.en ? "Restart" : "Reiniciar"; confirm: true; onActivated: Quickshell.execDetached(["systemctl", "reboot"]) }
            PowerButton { icon: Theme.glyph.power; label: surf.en ? "Power off" : "Desligar"; confirm: true; onActivated: Quickshell.execDetached(["systemctl", "poweroff"]) }
        }
    }

    // notifications kept by the shell (asked through its IPC; nothing is shown when the shell is not running)
    QtObject {
        id: notifs
        property int count: 0
        property bool known: false
    }
    Process {
        id: notifProc
        command: ["quickshell", "ipc", "call", "notifs", "count"]
        stdout: StdioCollector {
            onStreamFinished: { const n = parseInt(text.trim()); notifs.known = !isNaN(n); if (!isNaN(n)) notifs.count = n }
        }
        onExited: code => { if (code !== 0) notifs.known = false }
    }
    Timer { interval: 15000; repeat: true; triggeredOnStart: true; running: surf.primary; onTriggered: if (!notifProc.running) notifProc.running = true }

    Component.onCompleted: if (primary) pass.focusInput()
}
