import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell.Widgets
import "../core"

// A card of the panel lock screen that fills up like a glass: an icon and a caption on top, the reading at the
// bottom, and a liquid layer as high as `level` (0..1). The texts exist twice, light over the glass and dark inside
// the liquid (masked by it), so a reading the surface crosses stays readable on both sides.
// Motion: the card is poured once, `delay` ms after it is made; then the surface follows the level, sloshes in
// proportion to the change, and keeps swaying gently while `tick` advances (the user's choice; Settings > animations off
// keeps it still).
Item {
    id: card
    property string icon: ""
    property string caption: ""
    property string value: ""           // bottom right, large
    property string note: ""            // bottom left, small
    property real level: 0              // 0..1
    property color surface: Theme.accent
    property color deep: Theme.accent
    property color ink: "#000000"       // text inside the liquid
    default property alias content: extra.data      // drawn over everything (the net card's button and rates)

    property int delay: 0
    property bool ready: false
    property real shown: 0              // the level on screen
    property real swing: 0              // px: how far the surface leans now (0 = at rest)
    property real push: 0               // px: how far this change makes it lean
    Timer { running: true; interval: Theme.dur(card.delay) + 1; onTriggered: { card.ready = true; card.follow() } }
    onLevelChanged: if (ready) follow()
    function follow() {
        const to = Math.max(0, Math.min(1, level)), by = to - shown
        if (by === 0) return
        rise.stop()
        rise.duration = Theme.dur(shown === 0 ? 1100 : 700)
        rise.to = to; rise.start()
        if (Math.abs(by) < 0.1) return                  // everyday jitter only moves the level: at rest nothing sloshes
        push = Math.max(-8, Math.min(8, by * height * 0.3))
        slosh.restart()
    }
    NumberAnimation { id: rise; target: card; property: "shown"; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
    component Lean: NumberAnimation { target: card; property: "swing"; easing.type: Easing.InOutSine }
    SequentialAnimation {
        id: slosh
        Lean { to: card.push; duration: Theme.dur(200) }
        Lean { to: -card.push * 0.62; duration: Theme.dur(300) }
        Lean { to: card.push * 0.34; duration: Theme.dur(300) }
        Lean { to: -card.push * 0.14; duration: Theme.dur(300) }
        Lean { to: 0; duration: Theme.dur(260) }
    }

    // the sway, from the panel's clock. Each card has its own period and starts elsewhere in it, so the five never move
    // together. `beat` carries the wave sideways by exactly one wave and leans the surface twice and three times a
    // turn, so the end meets the start
    property real tick: 0                          // s; does not advance = still
    readonly property real beat: tick * 1000 / (5600 + delay * 2) % 1
    readonly property real phase: (delay * 0.0137) % 1                  // where in its turn this card starts
    readonly property real crest: 2.8               // px: half the height of the wave
    readonly property real wave: width * 0.9
    readonly property real spare: 14                // px kept beyond each side, for when it leans
    readonly property real lean: Math.min(1, shown * height / 24)       // a puddle hardly leans
        * ((Config.animations ? 3.2 * Math.sin(4 * Math.PI * (beat + phase)) + 1.4 * Math.sin(6 * Math.PI * (beat + phase)) : 0) + Math.atan(2 * swing / Math.max(1, width)) * 180 / Math.PI)
    readonly property string outline: {             // half waves from crest to trough, then down around the liquid
        const h = wave / 2, c = h * 0.3642, n = Math.ceil((width + wave + 2 * spare) / h), top = i => i % 2 ? 0 : 2 * crest
        let d = "M 0 " + top(0)
        for (let i = 0; i < n; i++) d += " C " + (i * h + c) + " " + top(i) + " " + ((i + 1) * h - c) + " " + top(i + 1) + " " + (i + 1) * h + " " + top(i + 1)
        return d + " V " + (height + 30) + " H 0 Z"
    }

    component Labels: Item {
        id: l
        property color main
        property color soft
        width: card.width; height: card.height
        Text {
            x: 17; y: 21 - height / 2
            textFormat: Text.PlainText; text: card.icon; color: l.soft
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
        }
        Text {
            anchors { right: parent.right; rightMargin: 14 }
            y: 21 - height / 2
            textFormat: Text.PlainText; text: card.caption; color: l.soft
            font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Medium
        }
        Text {
            anchors { right: parent.right; rightMargin: 12 }
            y: parent.height - 21 - height / 2
            textFormat: Text.PlainText; text: card.value; color: l.main
            font.family: Theme.font; font.pixelSize: 19; font.weight: Font.Bold
        }
        Text {
            x: 14; y: parent.height - 20 - height / 2
            textFormat: Text.PlainText; text: card.note; color: l.soft
            font.family: Theme.font; font.pixelSize: 11; font.weight: Font.Medium
        }
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: 24
        color: Palettes.alpha(Theme.p.bar, 0.5)
        Labels { main: Theme.foreground; soft: Theme.grayLight }
        // the liquid, as a texture of the card's size: what is drawn here is also the mask of the dark labels
        Item {
            id: water
            anchors.fill: parent
            visible: card.shown > 0.001
            layer.enabled: true
            Item {                                  // the surface: it leans around its middle
                y: card.height * (1 - card.shown)
                width: card.width; height: 1
                rotation: card.lean
                Shape {                             // drawn once, wider than the card by one wave; only its x moves
                    x: -card.spare - card.wave * ((card.beat + card.phase) % 1)
                    y: -card.crest
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: LinearGradient {
                            x1: 0; y1: 0; x2: 0; y2: card.height * 0.7
                            GradientStop { position: 0; color: card.surface }
                            GradientStop { position: 1; color: card.deep }
                        }
                        PathSvg { path: card.outline }
                    }
                }
            }
        }
        Labels { id: wet; visible: false; layer.enabled: true; main: card.ink; soft: Qt.alpha(card.ink, 0.85) }
        MultiEffect { anchors.fill: parent; visible: water.visible; source: wet; maskEnabled: true; maskSource: water }
        Item { id: extra; width: card.width; height: card.height }
    }
    Rectangle { anchors.fill: parent; radius: 24; color: "transparent"; border.width: 1; border.color: Theme.tint(0.05) }
}
