import QtQuick
import QtQuick.Effects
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
// The other monitors show the clock and the date.
// Motion, the default theme's told with LEDs. Locking: the wallpaper goes out of focus, a padlock lights up on a small
// LED matrix in the middle and snaps shut, a ring of dots runs out from it, and the blocks switch on behind the ring
// in hard steps, the clock first. Everything takes clicks and keys from the first frame, and the first key pressed
// ends the entrance at once. Unlocking runs it backwards, shorter: the blocks switch off together, the ring closes,
// the padlock opens and the wallpaper is back in focus (580 ms, as in lock.qml). Nothing loops.
// Settings > animations off: every duration is 0.
Item {
    id: skin
    required property Item frame
    readonly property bool primary: frame.primary
    readonly property date now: frame.now
    readonly property string lang: frame.lang
    readonly property bool en: frame.en
    function focusInput() { pass.focusInput() }

    property real token: 0      // the LED matrix is on screen, and its padlock lit
    property real shut: 0       // the padlock: 0 open, 1 shut
    property real key: 1        // the padlock is there (0: the dashboard took its place)
    property real wave: 0       // the ring of dots: 0 in the middle, 1 past the corners
    property real t: 0          // the blocks, switched on in order
    property real out: 0        // ... and off, together
    readonly property var auth: frame.auth
    Component.onCompleted: rise.start()
    component Beat: SequentialAnimation {
        id: beat
        property string what: ""
        property int wait: 0
        property int span: 200
        property real to: 1
        property var curve: [0.33, 1, 0.68, 1, 1, 1]
        PauseAnimation { duration: Theme.dur(beat.wait) }
        NumberAnimation { target: skin; property: beat.what; to: beat.to; duration: Theme.dur(beat.span); easing.type: Easing.BezierSpline; easing.bezierCurve: beat.curve }
    }
    ParallelAnimation {
        id: rise
        Beat { what: "token"; span: 240 }
        Beat { what: "shut"; wait: 300; span: 40 }
        Beat { what: "key"; to: 0; wait: 500; span: 140 }
        Beat { what: "wave"; wait: 460; span: 560 }
        Beat { what: "t"; wait: 500; span: 460 }
    }
    ParallelAnimation {
        id: hurry               // someone is already typing
        NumberAnimation { target: skin; properties: "token,shut,wave,t"; to: 1; duration: Theme.dur(140); easing.type: Easing.OutCubic }
        NumberAnimation { target: skin; property: "key"; to: 0; duration: Theme.dur(80) }
    }
    ParallelAnimation {
        id: fall
        Beat { what: "out"; span: 120 }
        Beat { what: "wave"; to: 0; wait: 40; span: 260; curve: Theme.easeIn }
        Beat { what: "key"; wait: 160; span: 90 }
        Beat { what: "shut"; to: 0; wait: 340; span: 40 }
        Beat { what: "token"; to: 0; wait: 450; span: 130 }
    }
    Connections {
        target: skin.auth
        function onBufferChanged() { if (skin.auth.buffer !== "" && rise.running && !skin.auth.leaving) { rise.stop(); hurry.start() } }
        function onLeavingChanged() { if (skin.auth.leaving) { rise.stop(); hurry.stop(); skin.token = 1; skin.shut = 1; skin.wave = 1; fall.start() } }
    }
    // three brightness steps, as every surface of the theme switches on
    function step(v) { return Math.max(0, Math.min(1, Math.ceil(v * 3) / 3)) }
    // block i of n
    function lit(i, n) { return Math.min(step(t * (n + 2) - i), step(1 - out)) }

    // ── the ring of dots, and the padlock it comes from (main monitor) ──
    Item {
        id: ripple
        anchors.fill: parent
        visible: skin.primary && skin.wave > 0 && skin.wave < 1
        opacity: 0.7 * (1 - skin.wave)
        layer.enabled: visible
        layer.effect: MultiEffect { maskEnabled: true; maskSource: ring; maskThresholdMin: 0.5 }
        DotGrid { anchors.fill: parent; pitch: 24; dot: 5; strength: 1 }
    }
    Item {
        id: ring
        anchors.fill: parent
        visible: false
        layer.enabled: ripple.visible
        Rectangle {
            anchors.centerIn: parent
            width: 2 * (90 + skin.wave * Math.hypot(ring.width, ring.height) / 2); height: width; radius: width / 2
            color: "transparent"
            border.color: Theme.white; border.width: Math.min(width / 2, 50 + 170 * skin.wave)
        }
    }
    DashCard {
        id: seal
        anchors.centerIn: parent
        width: 184; height: 184; round: true
        visible: skin.primary && opacity > 0
        opacity: Math.min(skin.step(skin.token * 2), skin.step(skin.key))
        LedLock { anchors.centerIn: parent; anchors.verticalCenterOffset: -6; power: skin.token; shut: skin.shut }
    }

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
                color: Theme.grayLight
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
