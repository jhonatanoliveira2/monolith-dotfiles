import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../core"
import "../components"

// Content of one lock surface (lock/LockSurface.qml), also loaded alone by the tests. What both themes share lives
// here: the see-through background, the time, the notification count, the password check (`auth`) and the stage
// drawn for 1920 x 1080 and scaled to the screen. What the screen looks like is a skin of its own, so the two
// identities stay apart:
//   lock/LockPanel.qml   - the default theme, main monitor: a glass panel (weather, system, password, notifications,
//                          media); the desktop goes out of focus behind it
//   lock/LockDefault.qml - the default theme, other monitors: the time and the date
//   lock/LockNothing.qml - the Nothing theme: the dot-matrix dashboard (Doto clock, cards, LED password)
// The background is always the screen behind the lock, never a flat fill: the default theme blurs the screenshot
// lock.sh took of this monitor; the Nothing theme blurs the wallpaper this monitor shows (lock.sh notes its path
// in <monitor>.wall and captures nothing, for privacy), darker, under its dot grid.
Rectangle {
    id: surf
    required property QtObject auth
    property string screenName: ""
    property bool primary: true
    property string shot: ""                // the screenshot behind the default theme ("" = none)
    property string wallNote: ""            // file holding the path of the wallpaper behind the Nothing theme
    readonly property string lang: Settings.language
    readonly property bool en: lang === "en"
    readonly property bool nothing: Theme.nothing
    color: nothing ? "#000000" : Theme.background

    // the time, refreshed on the minute (nothing on screen shows seconds)
    property date now: new Date()
    Timer {
        id: tick
        running: true
        interval: 60000 - (Date.now() % 60000) + 50
        onTriggered: { surf.now = new Date(); interval = 60000 - (Date.now() % 60000) + 50; restart() }
    }

    // the time in the format chosen in Settings: "13" "05" "", or "1" "05" "PM"
    readonly property bool h24: Settings.clock24 !== false
    readonly property string hours: h24 ? Qt.formatTime(now, "HH") : String(now.getHours() % 12 || 12)
    readonly property string minutes: Qt.formatTime(now, "mm")
    readonly property string half: h24 ? "" : now.getHours() < 12 ? "AM" : "PM"

    // ── background: the screen behind the lock, out of focus ──
    FileView { id: wallFile; path: surf.nothing && surf.wallNote ? surf.wallNote : ""; blockLoading: true; printErrors: false }
    readonly property string wall: surf.nothing && surf.wallNote ? String(wallFile.text() || "").trim() : ""
    Image {
        id: bgImg
        anchors.fill: parent
        visible: false
        source: surf.nothing ? (surf.wall ? "file://" + surf.wall : "") : (surf.shot ? "file://" + surf.shot : "")
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
    }
    // 0 = the screen as it was, 1 = out of focus. Default: it goes out of focus as the lock appears and comes back
    // into focus on unlock, so the desktop returns where it was; Nothing: the wallpaper stays soft and dark
    property real defocus: nothing ? 1 : 0
    Component.onCompleted: if (!nothing) blurIn.start()
    NumberAnimation { id: blurIn; target: surf; property: "defocus"; to: 1; duration: Theme.dur(460); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
    SequentialAnimation {
        id: blurOut
        PauseAnimation { duration: Theme.dur(280) }      // the panel closes first (580 ms in all, as in lock.qml)
        NumberAnimation { target: surf; property: "defocus"; to: 0; duration: Theme.dur(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
    }
    Connections { target: surf.auth; function onLeavingChanged() { if (surf.auth.leaving && !surf.nothing) { blurIn.stop(); blurOut.start() } } }
    MultiEffect {
        visible: bgImg.status === Image.Ready
        anchors.fill: parent
        source: bgImg
        autoPaddingEnabled: surf.nothing        // (the default theme's screen keeps its edges: no dark band around it)
        blurEnabled: true; blurMax: 64; blur: surf.defocus
        brightness: surf.nothing ? -0.5 : 0
        saturation: surf.nothing ? -1 : -0.15 * surf.defocus
    }
    Rectangle { visible: !surf.nothing; anchors.fill: parent; color: "#000000"; opacity: 0.22 * surf.defocus }
    // Nothing: the dot grid, and the halftone corner of the reference on its main monitor
    DotGrid { visible: surf.nothing; anchors.fill: parent; pitch: 32; dot: 2.2; color: Theme.white; strength: 0.16 }
    Halftone {
        visible: surf.nothing && surf.primary
        anchors { right: parent.right; bottom: parent.bottom }
        width: Math.round(parent.width * 0.42); height: Math.round(parent.height * 0.62)
        strength: 0.2
    }

    // Nothing: how many notifications the shell keeps (asked through its IPC; nothing is shown when the shell is not running)
    QtObject {
        id: notifs
        property int count: 0
        property bool known: false
    }
    readonly property QtObject notifications: notifs
    Process {
        id: notifProc
        command: ["quickshell", "ipc", "call", "notifs", "count"]
        stdout: StdioCollector {
            onStreamFinished: { const n = parseInt(text.trim()); notifs.known = !isNaN(n); if (!isNaN(n)) notifs.count = n }
        }
        onExited: code => { if (code !== 0) notifs.known = false }
    }
    Timer { interval: 15000; repeat: true; triggeredOnStart: true; running: surf.primary && surf.nothing; onTriggered: if (!notifProc.running) notifProc.running = true }

    // ── the skin, drawn for 1920 x 1080 ──
    readonly property real k: Math.max(0.4, Math.min(width / 1920, height / 1080))
    Item {
        id: stage
        width: surf.width / surf.k; height: surf.height / surf.k
        scale: surf.k; transformOrigin: Item.TopLeft
        Loader {
            id: skin
            anchors.fill: parent
            sourceComponent: surf.nothing ? nothingSkin : surf.primary ? panelSkin : defaultSkin
            onLoaded: if (surf.primary && item.focusInput) item.focusInput()
        }
    }
    Component { id: panelSkin; LockPanel { frame: surf } }
    Component { id: defaultSkin; LockDefault { frame: surf } }
    Component { id: nothingSkin; LockNothing { frame: surf } }
    // `primary` is known once the surface knows its monitor: the field takes the keyboard then
    onPrimaryChanged: if (primary && skin.item && skin.item.focusInput) skin.item.focusInput()
}
