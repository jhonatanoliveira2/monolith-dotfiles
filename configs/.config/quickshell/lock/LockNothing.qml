import QtQuick
import Quickshell
import "../core"
import "../services"
import "../components"
import "../dash"
import "../dash/dash.js" as Dash

// Lock screen of the Nothing theme (the frame, lock/LockContent.qml, gives the background, time and auth).
// The dot-matrix dashboard of the theme's reference, on the main monitor:
//   left   - Doto clock, the date in spaced capitals, greeting with the profile name, notifications + weather,
//            the LED password pill;
//   right  - weather, today, CPU/GPU gauge, now playing (hidden when nothing plays), system;
//   bottom right - suspend, reboot, power off (the last two ask for a second click).
// The other monitors show the clock and the date. Motion follows the theme's other surfaces: blocks switch on
// one after another in hard steps, like LEDs, and switch off together, faster, on unlock. Nothing loops.
Item {
    id: skin
    required property Item frame
    readonly property bool primary: frame.primary
    readonly property date now: frame.now
    readonly property string lang: frame.lang
    readonly property bool en: frame.en
    function focusInput() { pass.focusInput() }

    // reveal: 0 -> 1 on lock (blocks light up in order), back to 0 on unlock
    property real t: 0
    Component.onCompleted: rise.start()
    NumberAnimation { id: rise; target: skin; property: "t"; to: 1; duration: Theme.dur(520) }
    NumberAnimation { id: fall; target: skin; property: "t"; to: 0; duration: Theme.dur(200) }
    Connections { target: skin.frame.auth; function onLeavingChanged() { if (skin.frame.auth.leaving) { rise.stop(); fall.start() } } }
    // block i of n: off, then three brightness steps
    function lit(i, n) { return Math.max(0, Math.min(1, Math.ceil((t * (n + 2) - i) * 3) / 3)) }

    // the clock's font: Doto whenever it is there (the Nothing theme installs it), else the theme's own
    readonly property string dotFamily: Nothing.hasDot ? Nothing.fontDot : "Doto"
    readonly property bool dot: Nothing.hasDot || Qt.fontFamilies().indexOf("Doto") >= 0
    // the clock's size: as large as the reference, smaller when it would reach the cards (narrow screens, a wide
    // fallback font)
    readonly property real clockBase: dot ? 232 : 290
    readonly property real clockRoom: primary ? width - 104 - 734 - 70 - 150 : width - 100
    readonly property real clockSize: Math.floor(clockBase * Math.min(1, clockRoom / Math.max(1, clockM.advanceWidth + (dot ? 0 : -40))))
    TextMetrics {
        id: clockM
        font.family: skin.dot ? skin.dotFamily : Theme.font
        font.pixelSize: skin.clockBase
        font.weight: skin.dot ? Font.Black : Font.DemiBold
        text: "88:88"
    }

    // clock + date (every monitor)
    Column {
        id: left
        x: skin.primary ? 150 : (parent.width - width) / 2
        y: skin.primary ? 118 : (parent.height - height) / 2
        spacing: 0
        Row {
            id: clock
            opacity: skin.lit(0, 8)
            // x, not a conditional anchor: `primary` turns true only once the surface knows its monitor
            x: skin.primary ? (skin.dot ? -10 : -14) : (parent.width - width) / 2
            height: Math.round((skin.dot ? 230 : 250) * skin.clockSize / skin.clockBase)
            component Digits: Text {
                textFormat: Text.PlainText
                color: Theme.white
                font.family: skin.dot ? skin.dotFamily : Theme.font
                font.pixelSize: skin.clockSize
                font.weight: skin.dot ? Font.Black : Font.DemiBold
                font.letterSpacing: skin.dot ? 0 : -8
                font.variableAxes: ({ "ROND": Nothing.ledShape === "square" ? 0 : 100 })   // Doto's dots: the LED shape
                anchors.verticalCenter: parent.verticalCenter
            }
            Digits { text: skin.frame.hours }
            Digits { text: ":"; color: Theme.grayLight }
            Digits {
                text: skin.frame.minutes
                Caption { anchors { left: parent.right; leftMargin: 18; baseline: parent.baseline } text: skin.frame.half; color: Theme.grayLight; font.pixelSize: 24 }
            }
        }
        Caption {
            opacity: skin.lit(1, 8)
            x: skin.primary ? 0 : (parent.width - width) / 2
            text: Dash.dateLine(skin.now, skin.lang)
            color: Theme.grayLight
            font.pixelSize: 15
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 4
            topPadding: 30
        }

        // ── main monitor only ──
        Item { visible: skin.primary; width: 1; height: 84 }
        Column {
            visible: skin.primary
            opacity: skin.lit(2, 8)
            Text {
                textFormat: Text.PlainText
                // "Good morning," + the name, or "Good morning." when the profile is not to be shown on the lock
                text: Settings.profileOnLock ? Dash.greeting(skin.now.getHours(), skin.lang)
                    : Dash.greeting(skin.now.getHours(), skin.lang).replace(/,$/, ".")
                color: Theme.white
                font.family: Theme.fontSans; font.pixelSize: 60
                font.weight: Font.Light
            }
            Text {
                textFormat: Text.PlainText
                visible: Settings.profileOnLock
                text: Profile.name + "."
                color: Theme.grayMid
                font.family: Theme.fontSans; font.pixelSize: 60
                font.weight: Font.Light
                width: 820; elide: Text.ElideRight
            }
        }
        Item { visible: skin.primary; width: 1; height: 16 }
        Row {
            visible: skin.primary && (skin.frame.notifications.known || weather.has)
            opacity: skin.lit(3, 8)
            spacing: 26
            Row {
                visible: skin.frame.notifications.known
                spacing: 9
                Text { textFormat: Text.PlainText; text: Settings.dnd ? Theme.glyph.bellOff : Theme.glyph.bell; color: Theme.grayLight; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                Caption { text: Dash.notifText(skin.frame.notifications.count, skin.lang); color: Theme.grayLight; anchors.verticalCenter: parent.verticalCenter }
            }
            Row {
                visible: weather.has
                spacing: 9
                Text { textFormat: Text.PlainText; text: Weather.glyph; color: Theme.grayLight; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                Caption { text: Weather.temp + "° " + Weather.desc; color: Theme.grayLight; anchors.verticalCenter: parent.verticalCenter }
            }
        }
        Item { visible: skin.primary; width: 1; height: 30 }
        PasswordField {
            id: pass
            auth: skin.frame.auth
            visible: skin.primary
            opacity: skin.lit(4, 8)
        }
    }

    // ── widgets (main monitor) ──
    Column {
        visible: skin.primary
        anchors { right: parent.right; rightMargin: 104; top: parent.top; topMargin: 132 }
        spacing: 22
        Row {
            spacing: 22
            WeatherCard { id: weather; width: 230; height: 230; opacity: skin.lit(3, 8) }
            CalendarCard { width: 230; height: 230; opacity: skin.lit(4, 8) }
            GaugeCard { width: 230; height: 230; opacity: skin.lit(5, 8) }
        }
        MediaCard { id: media; width: 482; height: 230; visible: active; opacity: skin.lit(6, 8) }
        SystemCard { width: 734; height: 230; opacity: skin.lit(7, 8) }
    }

    // ── session (main monitor) ──
    Row {
        visible: skin.primary
        opacity: skin.lit(8, 8)
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 96; bottomMargin: 54 }
        spacing: 14
        PowerButton { icon: Theme.glyph.sleep; label: skin.en ? "Sleep" : "Suspender"; onActivated: Quickshell.execDetached(Config.sleepCommand.concat(["suspend"])) }
        PowerButton { icon: Theme.glyph.reboot; label: skin.en ? "Restart" : "Reiniciar"; confirm: true; onActivated: Quickshell.execDetached(["systemctl", "reboot"]) }
        PowerButton { icon: Theme.glyph.power; label: skin.en ? "Power off" : "Desligar"; confirm: true; onActivated: Quickshell.execDetached(["systemctl", "poweroff"]) }
    }
}
