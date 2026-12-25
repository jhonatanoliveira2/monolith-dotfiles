import QtQuick
import Quickshell
import "../core"
import "../services"
import "../components"
import "../dash"
import "../dash/dash.js" as Dash

// Lock screen of the default theme (the frame, lock/LockContent.qml, gives the background, time and auth).
// One calm centred stack over the desktop, which the frame takes out of focus: the time, the date, who is
// signed in, the password. Below, a row of quiet status chips (notifications, weather, battery, what is
// playing, with play / pause); bottom right, the session buttons. The other monitors show the time and the date.
// Motion: the content rises into place once the background has started to blur; on unlock it leaves faster and
// the desktop comes back into focus behind it. Nothing loops.
Item {
    id: skin
    required property Item frame
    readonly property bool primary: frame.primary
    readonly property date now: frame.now
    readonly property string lang: frame.lang
    readonly property bool en: frame.en
    function focusInput() { pass.focusInput() }

    property real t: 0
    Component.onCompleted: rise.start()
    SequentialAnimation {
        id: rise
        PauseAnimation { duration: Theme.dur(90) }
        NumberAnimation { target: skin; property: "t"; to: 1; duration: Theme.dur(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
    }
    NumberAnimation { id: fall; target: skin; property: "t"; to: 0; duration: Theme.dur(180); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeIn }
    Connections { target: skin.frame.auth; function onLeavingChanged() { if (skin.frame.auth.leaving) { rise.stop(); fall.start() } } }

    readonly property bool hasWeather: Weather.ok && Dash.fresh(Weather.fetchedAt, now.getTime(), 6 * 3600 * 1000)

    // ── the stack ──
    Column {
        id: stack
        anchors.horizontalCenter: parent.horizontalCenter
        y: (skin.primary ? 236 : (parent.height - height) / 2) + (1 - skin.t) * 22
        opacity: skin.t
        spacing: 0

        Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(skin.now, Settings.clock24 === false ? "h:mm" : "HH:mm")
            color: Theme.white
            font.family: Theme.fontSans; font.pixelSize: 172; font.weight: Font.Light
            font.letterSpacing: -6
            font.features: ({ "tnum": 1 })
        }
        Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 2
            text: Dash.dateLine(skin.now, skin.lang)
            color: Theme.grayLight
            font.family: Theme.font; font.pixelSize: 17
            font.letterSpacing: 0.4
        }

        // main monitor: who is signed in, and the password
        Item { visible: skin.primary; width: 1; height: 78 }
        Avatar {
            visible: skin.primary && Settings.profileOnLock
            anchors.horizontalCenter: parent.horizontalCenter
            width: 64; height: 64
            source: Profile.avatar; initial: Profile.initial
        }
        Text {
            textFormat: Text.PlainText
            visible: skin.primary
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: Settings.profileOnLock ? 14 : 0
            bottomPadding: 22
            text: Settings.profileOnLock ? Dash.greeting(skin.now.getHours(), skin.lang) + " " + Profile.name
                : Dash.greeting(skin.now.getHours(), skin.lang).replace(/,$/, "")
            color: Theme.grayLight
            font.family: Theme.fontSans; font.pixelSize: 19
        }
        PasswordField {
            id: pass
            anchors.horizontalCenter: parent.horizontalCenter
            auth: skin.frame.auth
            visible: skin.primary
        }
    }

    // ── status chips (main monitor) ──
    component Chip: Rectangle {
        id: chip
        property string glyph: ""
        property string text: ""
        property bool action: false             // the glyph is a button (play / pause)
        signal activated()
        height: 36
        width: chipRow.implicitWidth + 30
        radius: height / 2
        // see-through, like the background: the panel colour at a low alpha
        color: Palettes.alpha(Theme.p.panel, 0.34)
        border.width: 1; border.color: Theme.line
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 10
            Text {
                textFormat: Text.PlainText
                text: chip.glyph; anchors.verticalCenter: parent.verticalCenter
                color: chip.action && glyphMouse.containsMouse ? Theme.white : Theme.grayLight
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15
                MouseArea { id: glyphMouse; enabled: chip.action; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor; onClicked: chip.activated() }
            }
            Text {
                textFormat: Text.PlainText
                text: chip.text; anchors.verticalCenter: parent.verticalCenter
                color: Theme.grayLight
                font.family: Theme.font; font.pixelSize: 13
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 340)
            }
        }
    }
    Row {
        visible: skin.primary
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 64 - (1 - skin.t) * 12 }
        opacity: skin.t
        spacing: 10
        Chip {
            visible: skin.frame.notifications.known
            glyph: Settings.dnd ? Theme.glyph.bellOff : Theme.glyph.bell
            text: Dash.notifText(skin.frame.notifications.count, skin.lang)
        }
        Chip {
            visible: skin.hasWeather
            glyph: Weather.glyph
            text: Weather.temp + "°  " + Weather.desc
        }
        Chip {
            visible: Battery.present
            glyph: Battery.charging ? Theme.glyph.bolt : Theme.glyph.battery[Math.max(0, Math.min(4, Math.round(Battery.pct / 25)))]
            text: Math.round(Battery.pct) + "%"
        }
        Chip {
            visible: Settings.lockMedia && Media.player !== null && Media.title !== ""
            action: true
            glyph: Media.playing ? Theme.glyph.pause : Theme.glyph.play
            text: Media.title + (Media.artist ? "  ·  " + Media.artist : "")
            onActivated: Media.toggle()
        }
    }

    // ── session (main monitor) ──
    Row {
        visible: skin.primary
        opacity: skin.t
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 72; bottomMargin: 48 }
        spacing: 10
        PowerButton { icon: Theme.glyph.sleep; label: skin.en ? "Sleep" : "Suspender"; onActivated: Quickshell.execDetached(Config.sleepCommand.concat(["suspend"])) }
        PowerButton { icon: Theme.glyph.reboot; label: skin.en ? "Restart" : "Reiniciar"; confirm: true; onActivated: Quickshell.execDetached(["systemctl", "reboot"]) }
        PowerButton { icon: Theme.glyph.power; label: skin.en ? "Power off" : "Desligar"; confirm: true; onActivated: Quickshell.execDetached(["systemctl", "poweroff"]) }
    }
}
