import QtQuick
import QtQuick.Effects
import "../core"
import "../services"
import "../components"

// Bar player. Collapsed: cover + equalizer + the track title (artists only in the media menu) with a thin progress line (click opens the media
// menu, middle click plays/pauses, right click skips, scroll seeks). Hovering slides out the miniplayer next to
// the title: elapsed / total time, shuffle, previous, play-pause, next and repeat. The miniplayer is its own
// item (outside the button's mouse area) so its controls receive their clicks; it is independent of MediaMenu.
Item {
    id: root
    property string screenName: ""
    // a vertical bar only has room for the cover and the equalizer (the title and the miniplayer are hidden)
    readonly property bool vertical: Settings.barVertical
    visible: Media.player !== null
    implicitWidth: vertical ? Theme.barSize : lead.implicitWidth + mini.width
    implicitHeight: vertical ? lead.implicitHeight : Theme.barSize

    readonly property bool menuOpen: lead.active
    readonly property bool refined: !Theme.nothing && !root.vertical
    // default theme, horizontal bar: the shape that rounds the cover (see CoverArt below)
    Item {
        id: coverMask
        width: 20; height: 20
        visible: false
        layer.enabled: root.refined
        Rectangle { anchors.fill: parent; radius: 4 }
    }
    // stays open briefly after the pointer leaves, so moving between title and controls never flickers
    property bool expanded: false
    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (hovered && !root.vertical) { closeMini.stop(); openMini.restart() }
            else { openMini.stop(); closeMini.restart() }
        }
    }
    Timer { id: openMini; interval: 120; onTriggered: root.expanded = true }
    Timer { id: closeMini; interval: 450; onTriggered: root.expanded = false }

    Component.onCompleted: Media.consumers++
    Component.onDestruction: Media.consumers--

    MenuButton {
        id: lead
        menu: "media"
        screenName: root.screenName
        pad: Theme.nothing ? 4 : 6
        spacing: 6

        onAlt: m => {
            if (m.button === Qt.MiddleButton) Media.toggle()
            else if (m.button === Qt.RightButton) Media.next()
        }
        property real acc: 0
        onScrolled: w => {
            acc += w.angleDelta.y
            while (Math.abs(acc) >= 120) { Media.seekBy(acc > 0 ? 5 : -5); acc -= acc > 0 ? 120 : -120 }
        }

        CoverArt {
            width: 20; height: 20; size: 40
            source: Media.art
            opacity: Media.playing ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: Theme.dur(200) } }
            // the whole cover is masked, both of its layers, so the crossfade between covers stays
            layer.enabled: root.refined
            layer.smooth: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: coverMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        }

        Item {
            width: Settings.showEqualizer ? eq.implicitWidth : glyph.implicitWidth
            height: root.vertical ? 16 : Theme.barSize
            Equalizer {
                id: eq
                visible: Settings.showEqualizer
                anchors.centerIn: parent
                height: 12
                running: Media.playing
                level: Media.level
                color: BarTheme.grayLight
            }
            BarTxt {
                id: glyph
                visible: !Settings.showEqualizer
                anchors.centerIn: parent
                text: Media.playing ? Theme.glyph.note : Theme.glyph.pause
                color: Media.playing ? BarTheme.grayLight : BarTheme.grayMid
            }
        }

        Item {
            visible: !root.vertical
            width: label.width
            height: Theme.barSize
            TextMetrics { id: cw; font: label.font; text: "0" }
            BarTxt {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                // follows the text, clamped to the min / max characters set in Settings › Bar
                width: Math.max(Config.titleMin * cw.advanceWidth, Math.min(implicitWidth, Config.titleMax * cw.advanceWidth))
                text: Media.title
                color: Media.playing || root.expanded ? BarTheme.grayLight : BarTheme.grayMid
                Behavior on color { ColorAnimation { duration: Theme.dur(200) } }
            }
            DotMeter {   // Nothing theme: the progress as a row of tiny LEDs
                visible: Theme.nothing && Media.length > 0
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 5 }
                dot: 2; gap: 2
                value: Media.progress
                litColor: BarTheme.grayLight; offColor: Qt.alpha(BarTheme.grayMid, 0.3)
            }
            Rectangle {   // progress line
                visible: !Theme.nothing && Media.length > 0
                anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 6 }
                width: parent.width; height: 1
                color: BarTheme.grayDark
                Rectangle {
                    width: parent.width * Media.progress; height: 1
                    color: BarTheme.grayLight
                    Behavior on width { NumberAnimation { duration: Theme.dur(900); easing.type: Easing.Linear } }
                }
            }
        }
    }

    // ── miniplayer (hover) ─────────────────────────────────────────────
    Item {
        id: mini
        visible: !root.vertical
        anchors.left: lead.right
        height: parent.height
        readonly property bool open: root.expanded && !root.menuOpen
        width: open ? box.width + 4 : 0
        clip: true
        // default theme: in on the strong ease-out, out faster; Nothing theme: as it was
        readonly property int inMs: 220
        readonly property int outMs: Theme.nothing ? 220 : 150
        Behavior on width { NumberAnimation { duration: Theme.dur(mini.open ? mini.inMs : mini.outMs)
                            easing.type: Theme.nothing ? Easing.OutCubic : Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }

        Rectangle {
            id: box
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            width: ctl.implicitWidth + 12
            height: parent.height - 2 * Theme.barPlateInset
            radius: height / 2                // a capsule in both themes, like the modules' plates
            // light glass over the bar (follows its opacity setting); the bright controls keep it readable
            color: Palettes.alpha(Theme.p.panel, Settings.opaque ? 1 : Math.min(0.5, Config.barOpacity * 0.6))
            border.width: 1
            border.color: BarTheme.line
            opacity: mini.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(mini.open ? 180 : (Theme.nothing ? 180 : 120)) } }
            transform: Translate {
                x: mini.open ? 0 : -10
                Behavior on x { NumberAnimation { duration: Theme.dur(mini.open ? mini.inMs : mini.outMs)
                                easing.type: Theme.nothing ? Easing.OutCubic : Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
            }

            Row {
                id: ctl
                anchors.centerIn: parent
                spacing: 0
                component Ctl: Item {
                    id: c
                    property string g: ""
                    property bool on: false
                    property bool usable: true
                    signal hit()
                    visible: usable
                    width: 22; height: 22
                    Rectangle { anchors.fill: parent; radius: Theme.nothing ? 4 : height / 2
                                color: m.pressed ? BarTheme.pressed : m.containsMouse ? BarTheme.hover : "transparent"
                                border.width: c.on ? 1 : 0; border.color: BarTheme.accent }
                    // default theme: a lighter press on the strong ease-out; Nothing: as it was
                    BarTxt { anchors.centerIn: parent; text: c.g; color: m.containsMouse || c.on ? BarTheme.white : BarTheme.grayLight; font.pixelSize: 13
                          scale: m.pressed ? (Theme.nothing ? 0.88 : 0.92) : 1
                          Behavior on scale { NumberAnimation { duration: Theme.dur(Theme.nothing ? 90 : 110); easing.type: Theme.nothing ? Easing.Linear : Easing.OutCubic } } }
                    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: c.hit() }
                }
                BarTxt {
                    visible: Media.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: 6
                    text: Media.fmt(Media.position) + " / " + Media.fmt(Media.length)
                    color: BarTheme.foreground; font.pixelSize: Theme.small
                }
                Ctl { g: Theme.glyph.shuffle; usable: Media.canShuffle; on: Media.shuffle; onHit: Media.setShuffle(!Media.shuffle) }
                Ctl { g: Theme.glyph.prev; onHit: Media.previous() }
                Ctl { g: Media.playing ? Theme.glyph.pause : Theme.glyph.play; onHit: Media.toggle() }
                Ctl { g: Theme.glyph.next; onHit: Media.next() }
                Ctl { g: Media.loop === "track" ? Theme.glyph.repeatOne : Theme.glyph.repeat; usable: Media.canLoop; on: Media.loop !== "none"; onHit: Media.cycleLoop() }
            }
        }
    }
}
