import QtQuick
import "../core"
import "../components"

// Background of a dashboard card (lock screen; shared with the desktop widgets). The shape is the same in both
// themes (the reference dashboard's): rounded 28 px, or a circle (`round`). Only the surface changes:
//  - Nothing: near-black (~#0d0d0d) with an almost invisible border;
//  - default: the colour theme's panel over the blurred screenshot, with the theme's thin line.
// `fill` is the surface's opacity (1 on the lock screen; the widgets pass their own).
Rectangle {
    id: card
    property bool round: false
    property real fill: Theme.nothing ? 1 : 0.55
    readonly property real pad: Theme.nothing ? 24 : 20
    radius: round ? Math.min(width, height) / 2 : 28
    color: Theme.nothing ? Palettes.alpha("#0d0d0d", fill) : Palettes.alpha(Theme.p.panel, fill)
    border.width: 1
    border.color: Theme.nothing ? Palettes.alpha("#ffffff", 0.06) : Theme.line
}
