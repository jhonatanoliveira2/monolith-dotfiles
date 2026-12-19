import QtQuick
import QtQuick.Effects
import Quickshell
import "../core"
import "../services"
import "../components"

// Compact player: cover, title and artist, one line for progress or volume, transport. The history button opens the
// recent tracks and the search below it.
MenuWindow {
    id: win
    menu: "media"
    panelWidth: 360
    maxHeight: 700
    hoverScroll: true

    // how long ago a track played; `at` in ms
    function ago(at, now) {
        if (!at) return ""
        const min = Math.max(0, Math.floor((now - at) / 60000))
        return min < 1 ? (Config.language === "en" ? "now" : "agora") : min < 60 ? min + " min"
             : min < 1440 ? Math.floor(min / 60) + " h" : Math.floor(min / 1440) + " d"
    }

    // round button of the controls line
    component Ctl: Rectangle {
        id: c
        property string g: ""
        property bool on: false          // shuffle / repeat: lit
        property bool open: false        // history / volume: what they show is open
        property bool big: false         // play / pause
        property bool usable: true
        property bool shown: true        // hidden buttons keep their place
        property bool wheel: false       // takes the wheel; the others leave it to the menu
        signal hit()
        signal scrolled(real notches)
        width: big ? 40 : 32; height: width; radius: width / 2
        opacity: !shown ? 0 : usable ? 1 : 0.35
        color: big ? (m.pressed ? Theme.grayLight : m.containsMouse ? Theme.foreground : Theme.white)
             : m.pressed ? Theme.pressed : open ? Theme.tint(0.14) : m.containsMouse ? Theme.hover : "transparent"
        // Nothing theme: thin rings, lit when on
        border.width: !big && (on || Theme.nothing) ? 1 : 0
        border.color: Theme.nothing && !on ? Nothing.line : Theme.grayLight
        scale: m.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: Theme.dur(90) } }
        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
        Txt {
            anchors.centerIn: parent
            text: c.g; font.pixelSize: c.big ? 16 : 13
            color: c.big ? Theme.onAccent : c.on || c.open || m.containsMouse ? Theme.white : Theme.grayLight
        }
        MouseArea {
            id: m
            anchors.fill: parent
            hoverEnabled: true
            enabled: c.usable && c.shown
            onClicked: c.hit()
            onWheel: w => { if (c.wheel) c.scrolled(w.angleDelta.y / 120); else w.accepted = false }
        }
    }

    Item {
        id: ui
        readonly property var p: Media.player
        property bool historyOpen: false
        property bool volumeOpen: false
        readonly property bool volumeShown: volumeOpen && Media.hasVolume
        property real dragPos: -1          // seconds while dragging the progress bar (-1 = not dragging)
        readonly property string query: q.text.trim()
        readonly property var tracks: query !== "" ? Media.search(query).slice(0, 8)
            : Media.history.filter(h => h.title !== Media.title || h.artist !== Media.artist).slice(0, 4)

        width: parent ? parent.width : 0
        implicitHeight: col.implicitHeight

        Component.onCompleted: { Media.consumers++; Media.sync(); reset() }
        Component.onDestruction: Media.consumers--
        // the window outlives its closing for a moment: every opening starts over
        Connections { target: win; function onShownChanged() { if (win.shown) ui.reset() } }
        function reset() { volumeOpen = false; dragPos = -1; showHistory(p === null) }
        function showHistory(on) {
            historyOpen = on
            q.text = ""
            Qt.callLater(on ? focusSearch : focusPlayer)      // once the search is visible
        }
        function focusSearch() { q.forceActiveFocus() }
        function focusPlayer() { ui.forceActiveFocus() }
        onPChanged: if (p === null && !historyOpen) showHistory(true)

        // MenuWindow closes on Esc through a Shortcut: a search in progress takes the key first
        function claimEscape(e) { e.accepted = e.key === Qt.Key_Escape && q.text !== "" }
        Keys.onShortcutOverride: e => claimEscape(e)
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape && q.text !== "") q.text = ""
            else if (q.activeFocus) return
            else if (e.key === Qt.Key_Space) { if (!e.isAutoRepeat) Media.toggle() }
            else if (e.key === Qt.Key_Left) Media.seekBy(-5)
            else if (e.key === Qt.Key_Right) Media.seekBy(5)
            else return
            e.accepted = true
        }

        function nudgeVolume(notches) { Media.setVolume(Media.volume + notches * Config.volumeStep / 100); volumeOpen = true; volumeIdle.restart() }
        Timer { id: volumeIdle; interval: 3000; running: ui.volumeShown && !held.active; onTriggered: ui.volumeOpen = false }

        // CoverArt with round corners, for a Loader with `pic`, `decode` and `corner`. Its square hairline falls outside
        // the mask; a round one replaces it. Not an inline component: a running shell cannot reload a file that gains one.
        Component {
            id: roundCover
            Item {
                id: cv
                readonly property var to: parent
                // the loaded picture's own proportion, not the player's
                readonly property bool wide: art.hasArt && art.front.implicitWidth > 1.3 * art.front.implicitHeight
                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.smooth: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                    CoverArt { id: art; anchors { fill: parent; margins: -1 } size: cv.to ? cv.to.decode : 64; source: cv.to ? cv.to.pic : "" }
                }
                Item {
                    id: mask
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    Rectangle { anchors.fill: parent; radius: hairline.radius }
                }
                Rectangle { id: hairline; anchors.fill: parent; radius: cv.to ? cv.to.corner : 0; color: "transparent"; border.width: 1; border.color: Theme.line }
            }
        }

        Column {
            id: col
            x: 4; width: parent.width - 8          // 12 px from the panel's edge, with MenuWindow's 8
            topPadding: 4; bottomPadding: 4
            spacing: 8

            Txt {
                visible: ui.p === null
                width: parent.width; height: 24
                horizontalAlignment: Text.AlignHCenter
                text: Strings.t("noPlayer"); color: Theme.grayMid; font.bold: false
            }

            // ── cover and text ──────────────────────────────────────────
            Item {
                visible: ui.p !== null
                width: parent.width; height: 72
                Loader {
                    id: cover
                    property string pic: Media.art
                    property int decode: 144
                    property int corner: 8
                    width: item && item.wide ? 128 : 72; height: 72
                    sourceComponent: roundCover
                    scale: coverHover.hovered ? 1.03 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
                    HoverHandler { id: coverHover }
                    TapHandler { onTapped: if (ui.p && ui.p.canRaise) { Popups.close(); ui.p.raise() } }
                }
                Column {
                    anchors { left: cover.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 3
                    Txt {
                        width: parent.width
                        text: Media.title; textFormat: Text.PlainText; color: Theme.white
                        font.family: Theme.fontSans; font.pixelSize: 14
                        wrapMode: Text.Wrap; maximumLineCount: 2
                    }
                    Txt { visible: text !== ""; width: parent.width; text: Media.artist; textFormat: Text.PlainText; maximumLineCount: 1; font.bold: false }
                }
            }

            // ── progress, or volume in its place ────────────────────────
            Item {
                visible: ui.p !== null
                width: parent.width; height: 20

                Item {
                    id: progress
                    visible: !ui.volumeShown && Media.length > 0
                    onVisibleChanged: if (!visible) ui.dragPos = -1      // the track changed under a drag
                    anchors.fill: parent
                    readonly property real at: ui.dragPos >= 0 ? ui.dragPos : Media.position
                    // both times as wide as the longest one this track can show
                    TextMetrics { id: widest; font: elapsed.font; text: "-" + Media.fmt(Media.length).replace(/\d/g, "0") }
                    Txt { color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false; id: elapsed; anchors { left: parent.left; verticalCenter: parent.verticalCenter } width: Math.ceil(widest.advanceWidth); elide: Text.ElideNone; text: Media.fmt(progress.at) }
                    ThinSlider {
                        anchors { left: elapsed.right; leftMargin: 8; right: remaining.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        enabled: ui.p !== null && ui.p.canSeek      // read-only otherwise
                        onEnabledChanged: ui.dragPos = -1
                        value: Media.length > 0 ? progress.at / Media.length : 0
                        step: Media.length > 0 ? 5 / Media.length : 0.02
                        onMoved: v => ui.dragPos = v * Media.length
                        onReleased: { if (ui.dragPos >= 0) { Media.seekTo(ui.dragPos); ui.dragPos = -1 } }
                    }
                    Txt { color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false; id: remaining; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: elapsed.width; elide: Text.ElideNone; horizontalAlignment: Text.AlignRight; text: "-" + Media.fmt(Media.length - progress.at) }
                }

                Item {
                    visible: ui.volumeShown
                    anchors.fill: parent
                    TextMetrics { id: full; font: percent.font; text: "100%" }
                    Txt { id: speaker; anchors { left: parent.left; verticalCenter: parent.verticalCenter } width: 20; text: volumeButton.g; color: Theme.grayMid }
                    ThinSlider {
                        anchors { left: speaker.right; leftMargin: 8; right: percent.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        value: Media.volume
                        step: Config.volumeStep / 100
                        onMoved: v => { Media.setVolume(v); volumeIdle.restart() }
                    }
                    Txt { color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false; id: percent; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Math.ceil(full.advanceWidth); elide: Text.ElideNone; horizontalAlignment: Text.AlignRight; text: Math.round(Media.volume * 100) + "%" }
                    // above the slider, only watching: a held or moving pointer is in use
                    Item {
                        anchors.fill: parent
                        PointHandler { id: held }
                        HoverHandler { onPointChanged: if (ui.volumeShown && !held.active) volumeIdle.restart() }
                    }
                }
            }

            // ── controls ────────────────────────────────────────────────
            Item {
                visible: ui.p !== null
                width: parent.width; height: 40
                Ctl {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    g: Theme.glyph.history; open: ui.historyOpen
                    onHit: ui.showHistory(!ui.historyOpen)
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Ctl { anchors.verticalCenter: parent.verticalCenter; g: Theme.glyph.shuffle; shown: Media.canShuffle; on: Media.shuffle; onHit: Media.setShuffle(!Media.shuffle) }
                    Ctl { anchors.verticalCenter: parent.verticalCenter; g: Theme.glyph.prev; usable: !!ui.p && (ui.p.canGoPrevious || ui.p.canSeek); onHit: Media.previous() }
                    Ctl { big: true; g: Media.playing ? Theme.glyph.pause : Theme.glyph.play; usable: !!ui.p && ui.p.canTogglePlaying; onHit: Media.toggle() }
                    Ctl { anchors.verticalCenter: parent.verticalCenter; g: Theme.glyph.next; usable: !!ui.p && ui.p.canGoNext; onHit: Media.next() }
                    Ctl { anchors.verticalCenter: parent.verticalCenter; g: Media.loop === "track" ? Theme.glyph.repeatOne : Theme.glyph.repeat; shown: Media.canLoop; on: Media.loop !== "none"; onHit: Media.cycleLoop() }
                }
                Ctl {
                    id: volumeButton
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    g: Media.volume < 0.01 ? Theme.glyph.volMuted : Media.volume < 0.35 ? Theme.glyph.volLow : Theme.glyph.vol
                    shown: Media.hasVolume; open: ui.volumeShown; wheel: true
                    onHit: ui.volumeOpen = !ui.volumeOpen
                    onScrolled: notches => ui.nudgeVolume(notches)
                }
            }

            // ── players, one line (drag it sideways when they do not fit) ─
            Flickable {
                visible: Media.players.length > 1
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, switcher.width); height: 26
                contentWidth: switcher.width
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Row {
                    id: switcher
                    spacing: 4
                    Repeater {
                        model: Media.players
                        delegate: Btn {
                            required property var modelData
                            compact: true
                            icon: modelData.isPlaying ? Theme.glyph.play : ""
                            text: String(modelData.identity || "?")
                            active: modelData === Media.player
                            onActivated: Media.choose(modelData)
                        }
                    }
                }
            }

            Txt { color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false;   // YouTube Music without its API server: say why shuffle / repeat are missing
                visible: ui.p !== null && Media.useYtm && !Media.ytmOk
                width: parent.width
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; elide: Text.ElideNone
                text: (Media.ytmError ? Media.ytmError + " — " : "") + Strings.t("ytmHint")
            }

            // ── history and search ──────────────────────────────────────
            Rectangle { visible: ui.historyOpen; width: parent.width; height: 1; color: Theme.line }
            Rectangle {
                visible: ui.historyOpen
                width: parent.width; height: 32; radius: 16
                color: Theme.tint(0.07)
                Txt { x: 12; width: 16; height: parent.height; text: Theme.glyph.search; color: Theme.grayMid; visible: !Theme.nothing }
                PulseLed { visible: Theme.nothing; x: 15; anchors.verticalCenter: parent.verticalCenter; active: q.activeFocus }
                TextInput {
                    id: q
                    anchors { fill: parent; leftMargin: 34; rightMargin: 12 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.white; selectionColor: Theme.grayMid
                    font.family: Theme.font; font.pixelSize: Theme.fontSize
                    clip: true; selectByMouse: true
                    Keys.onShortcutOverride: e => ui.claimEscape(e)
                    onAccepted: if (ui.query !== "") { Media.searchProvider(ui.query); Popups.close() }
                    Txt { visible: q.text === ""; anchors.fill: parent; text: Theme.nothing ? Strings.t("searchTracks").toUpperCase() : Strings.t("searchTracks")
                          color: Theme.grayMid; font.bold: false; font.letterSpacing: Theme.nothing ? 1.5 : 0 }
                }
            }
            Txt {
                color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false
                visible: ui.historyOpen && ui.query !== "" && ui.tracks.length === 0
                width: parent.width; leftPadding: 12; rightPadding: 12
                text: Strings.t("searchHint"); wrapMode: Text.Wrap
            }
            Column {
                visible: ui.historyOpen && ui.tracks.length > 0
                width: parent.width
                SystemClock { id: clock; enabled: ui.historyOpen; precision: SystemClock.Minutes }
                Repeater {
                    model: ui.historyOpen ? ui.tracks : []
                    delegate: Rectangle {
                        required property var modelData
                        width: parent ? parent.width : 0; height: 44; radius: Theme.radius
                        color: rm.pressed ? Theme.pressed : rm.containsMouse ? Theme.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                        Loader {
                            id: th
                            property string pic: modelData.cover || modelData.art || ""
                            property int decode: 72
                            property int corner: 6
                            x: 4; anchors.verticalCenter: parent.verticalCenter
                            width: 36; height: 36
                            sourceComponent: roundCover
                        }
                        Column {
                            anchors { left: th.right; leftMargin: 10; right: when.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            Txt { width: parent.width; text: modelData.title; textFormat: Text.PlainText; maximumLineCount: 1; color: modelData.title === Media.title && modelData.artist === Media.artist ? Theme.white : Theme.grayLight }
                            Txt { color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false; visible: text !== ""; width: parent.width; text: modelData.artist; textFormat: Text.PlainText; maximumLineCount: 1 }
                        }
                        Txt { color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false; id: when; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } text: win.ago(modelData.at, Math.max(clock.date, Date.now())) }
                        MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: Media.replay(modelData) }
                    }
                }
            }
        }
    }
}
