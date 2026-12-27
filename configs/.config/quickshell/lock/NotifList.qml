import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../dash/dash.js" as Dash
import "panel.js" as P

// The notifications card of the panel lock screen. The shell owns the notification daemon, so the list is asked
// through its IPC (`notifs list`) once and again each time it says something changed (`ipc listen notifs changed`):
// nothing polls. Grouped by application, newest first; the chevron opens a group. "Clear" acts on the shell
// (`notifs clear`); "Silent" only says that it is on, since a change here would outlive the lock. With Settings >
// Profile > notifications off (`details`), only their number is asked for and shown.
// Texts come from any program: they are drawn as plain text, and an icon is only a theme name or a local file that
// lock/SafeFile.qml accepts, so nothing is fetched while the screen is locked.
// Motion: the first list comes with the panel; after that a new group grows in at the top and pushes the others
// down, a group opens and closes by its height, and "Clear" slides the list out before it is cleared.
Rectangle {
    id: card
    required property date now
    property bool en: false
    property color accent: Theme.accent
    property color badge: Theme.accent
    property bool known: true               // the shell answered the last question
    property var groups: []
    property int count: 0                   // how many there are, when that is all that is shown
    readonly property bool details: Settings.loadError === "" && Settings.lockNotifs
    onDetailsChanged: { if (!details) groups = []; ask() }
    property bool answered: false           // the first list came (until then nothing is said about it)
    property bool settled: false            // the panel has arrived: from now on what is new moves in
    Timer { running: true; interval: Theme.dur(700) + 1; onTriggered: card.settled = true }
    readonly property var byApp: { const m = {}; for (const g of groups) m[g.app] = g; return m }
    readonly property var blank: ({ app: "", icon: "", time: 0, critical: false, fresh: false, items: [{ summary: "", body: "" }] })
    property real gone: 0                   // 1 = the list slid out (Clear)
    property var open: ({})                 // application -> its group is open
    readonly property double lockedAt: Date.now()
    radius: 14
    color: Palettes.alpha(Theme.p.bar, 0.36)
    border.width: 1; border.color: Theme.tint(0.05)

    // (nothing is asked until the settings are read: they say whether the texts may be shown)
    Component.onCompleted: ask()
    Connections { target: Settings; function onLoadedChanged() { card.ask() } }
    function ask() { if (!Settings.loaded) return; if (lister.running) lister.again = true; else lister.running = true }
    Process {
        id: lister
        property bool again: false          // something changed while it was asking
        command: ["quickshell", "ipc", "call", "notifs", card.details ? "list" : "count"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const v = JSON.parse(text), list = Array.isArray(v)
                    card.groups = list && card.details ? P.group(v, card.lockedAt) : []
                    card.count = list ? v.length : Number(v)
                    card.known = true; retry.interval = 5000
                }
                catch (e) { card.groups = []; card.known = false; retry.restart() }     // e.g. the shell was reloading
            }
        }
        onExited: { card.answered = true; if (card.groups.length === 0 || !wipe.running) card.gone = 0; if (again) { again = false; Qt.callLater(card.ask) } }
    }
    Process {
        id: listener
        running: true
        command: ["quickshell", "ipc", "listen", "notifs", "changed"]
        stdout: SplitParser { onRead: soon.restart() }
        onExited: retry.restart()           // the shell went away or restarted: listen again, less and less often
    }
    Timer { id: soon; interval: 60; onTriggered: card.ask() }
    Timer { id: retry; interval: 5000; onTriggered: { interval = Math.min(interval * 2, 120000); listener.running = true; card.ask() } }

    // ── header ──
    Text {
        x: 15; y: 27 - height / 2
        textFormat: Text.PlainText; text: card.en ? "Notifications" : "Notificações"; color: Theme.foreground
        font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Medium
    }
    Row {
        anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 11 }
        spacing: 6
        Pill {
            action: true; radius: 9; pad: 10
            visible: card.groups.length > 0
            icon: Theme.g(0xf0156); text: card.en ? "Clear" : "Limpar"
            onActivated: wipe.restart()
        }
        Pill {
            visible: Settings.dnd
            radius: 9; pad: 10
            on: true; accent: card.accent
            icon: Theme.g(0xf009b); text: card.en ? "Silent" : "Silêncio"
        }
    }

    SequentialAnimation {
        id: wipe
        NumberAnimation { target: card; property: "gone"; to: 1; duration: Theme.dur(180); easing.type: Easing.OutCubic }
        ScriptAction { script: { Quickshell.execDetached(["quickshell", "ipc", "call", "notifs", "clear"]); back.restart() } }
    }
    Timer { id: back; interval: 1500; onTriggered: card.gone = 0 }      // the shell did not clear it: show it again

    // ── empty / unavailable ──
    Column {
        visible: opacity > 0
        opacity: card.answered && card.groups.length === 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.dur(220); easing.type: Easing.OutCubic } }
        anchors.centerIn: parent
        spacing: 10
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText; text: Theme.g(0xf009c); color: Theme.grayMid      // bell, outline
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 30
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: card.known ? Dash.notifText(card.count, Settings.language) : (card.en ? "Notifications unavailable" : "Notificações indisponíveis")
            color: Theme.grayLight
            font.family: Theme.font; font.pixelSize: 12
        }
    }

    // ── groups ──
    Flickable {
        anchors { fill: parent; topMargin: 52; leftMargin: 11; rightMargin: 11; bottomMargin: 11 }
        contentHeight: list.implicitHeight
        opacity: 1 - card.gone
        transform: Translate { x: card.gone * 24 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: list
            width: parent.width
            spacing: 6
            Repeater {
                model: ScriptModel { values: card.groups.map(g => g.app) }       // by name: an update keeps the rows
                delegate: Rectangle {
                    id: row
                    required property string modelData
                    readonly property var group: card.byApp[modelData] || card.blank
                    readonly property var newest: group.items[0]
                    readonly property bool opened: card.open[modelData] === true
                    readonly property bool many: group.items.length > 1
                    property real grow: 1
                    Component.onCompleted: if (card.settled) enter.start()
                    NumberAnimation { id: enter; target: row; property: "grow"; from: 0; to: 1; duration: Theme.dur(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
                    property real full: body.implicitHeight + 20
                    Behavior on full { enabled: card.settled; NumberAnimation { duration: Theme.dur(220); easing.type: Easing.OutCubic } }
                    opacity: grow
                    clip: true
                    width: list.width
                    height: full * grow
                    radius: 11
                    color: rowMouse.containsMouse || opened ? Theme.tint(0.12) : many ? Theme.tint(0.09) : Theme.tint(0.03)
                    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                    function flip() { card.open = Object.assign({}, card.open, { [modelData]: !opened }) }
                    MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.flip() }

                    Rectangle {
                        id: iconBox
                        x: 10; y: 10
                        width: 40; height: 40; radius: 10
                        color: Theme.tint(0.08)
                        readonly property string named: P.iconName(row.group.icon)
                        SafeFile { id: iconFile; paths: [P.localPath(row.group.icon)].filter(p => p) }
                        Image {
                            id: appIcon
                            anchors.centerIn: parent
                            width: 26; height: 26
                            sourceSize: Qt.size(52, 52)
                            asynchronous: true
                            source: iconBox.named !== "" ? Quickshell.iconPath(iconBox.named, true) : iconFile.url
                        }
                        Text {
                            visible: appIcon.status !== Image.Ready
                            anchors.centerIn: parent
                            textFormat: Text.PlainText; text: Theme.g(0xf009a); color: card.accent
                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
                        }
                    }
                    Column {
                        id: body
                        x: 62; y: 10
                        width: row.width - x - 12
                        spacing: 4
                        Item {
                            width: body.width; height: 40
                            Row {
                                y: 3
                                spacing: 6
                                Text {
                                    id: appName
                                    width: Math.min(implicitWidth, body.width - side.width - since.width - 14); elide: Text.ElideRight
                                    textFormat: Text.PlainText; text: row.group.app; color: Theme.foreground
                                    font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
                                }
                                Text {
                                    id: since
                                    anchors.baseline: appName.baseline
                                    readonly property string when: P.ago(row.group.time, card.now.getTime(), card.en)
                                    textFormat: Text.PlainText; text: when ? "· " + when : ""; color: Theme.grayLight
                                    font.family: Theme.font; font.pixelSize: 11
                                }
                            }
                            Text {
                                visible: !row.opened
                                y: 22
                                width: parent.width - side.width - 8; elide: Text.ElideRight; maximumLineCount: 1
                                textFormat: Text.PlainText; text: P.line(row.newest).replace(/\s+/g, " "); color: Theme.grayLight
                                font.family: Theme.font; font.pixelSize: 11
                            }
                            Text {
                                visible: row.opened
                                y: 22
                                textFormat: Text.PlainText
                                text: row.group.items.length + (row.many ? (card.en ? " notifications" : " notificações") : (card.en ? " notification" : " notificação"))
                                color: Theme.grayLight
                                font.family: Theme.font; font.pixelSize: 11
                            }
                            Row {
                                id: side
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                spacing: 6
                                Rectangle {
                                    id: tally
                                    readonly property int n: row.group.items.length
                                    onNChanged: if (card.settled && enter.running === false) bump.restart()
                                    NumberAnimation { id: bump; target: tally; property: "scale"; from: 1.22; to: 1; duration: Theme.dur(260); easing.type: Easing.OutCubic }
                                    visible: row.many
                                    width: 26; height: 26; radius: 8; color: Palettes.alpha(Theme.p.bar, 0.22)
                                    Text {
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText; text: Math.min(99, row.group.items.length); color: Theme.foreground
                                        font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Bold
                                    }
                                }
                                Rectangle {
                                    width: 28; height: 28; radius: 8; color: Theme.tint(0.09)
                                    Text {
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText; text: Theme.g(0xf0140); color: Theme.grayLight     // chevron
                                        rotation: row.opened ? 180 : 0
                                        Behavior on rotation { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } }
                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                                    }
                                }
                            }
                            // arrived while the screen was locked, or critical
                            Rectangle {
                                visible: row.group.fresh || row.group.critical
                                width: 7; height: 7; radius: 3.5; color: card.badge
                                x: parent.width - 31; y: 2
                            }
                        }
                        Repeater {
                            model: row.opened ? row.group.items.slice(0, 8) : []
                            delegate: Column {
                                id: entry
                                required property var modelData
                                width: body.width
                                spacing: 1
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    textFormat: Text.PlainText; text: entry.modelData.summary; color: Theme.foreground
                                    font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                                }
                                Text {
                                    visible: text !== ""
                                    width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
                                    textFormat: Text.PlainText; text: entry.modelData.body; color: Theme.grayLight
                                    font.family: Theme.font; font.pixelSize: 11
                                }
                                Item { width: 1; height: 4 }
                            }
                        }
                    }
                }
            }
        }
    }
}
