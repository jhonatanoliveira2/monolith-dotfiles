import QtQuick
import "../core"

// Card of the center menu, in the look of the theme:
//   default - a softly lit panel (a gradient the tab may tint, a light drop shadow, a hairline of light on top)
//             that fades and lifts into place `order` steps after it is created (menu open or tab switch);
//   Nothing - a flat near-black plate with the theme's line and dot grid, no shadow, that switches on in three
//             hard steps, one card after the other, like the theme's LEDs.
Rectangle {
    id: card
    property int order: 0
    property color topColor: Theme.tint(0.075)          // gradient, top to bottom (default theme)
    property color bottomColor: Theme.tint(0.03)
    readonly property bool nothing: Theme.nothing
    radius: nothing ? 20 : Theme.radius + 2
    border.width: 1; border.color: nothing ? Nothing.line : Theme.line
    gradient: Gradient {
        GradientStop { position: 0; color: card.nothing ? Nothing.surface : card.topColor }
        GradientStop { position: 1; color: card.nothing ? Nothing.surface : card.bottomColor }
    }
    // depth (default theme): shadow below, a hairline of light along the top edge
    Rectangle { visible: !card.nothing; z: -1; x: 1; y: 3; width: parent.width - 2; height: parent.height; radius: parent.radius; color: "#000000"; opacity: 0.16 }
    Rectangle { visible: !card.nothing; x: parent.radius; y: 1; width: parent.width - 2 * parent.radius; height: 1; color: Theme.tint(0.12) }
    DotGrid { anchors.fill: parent; anchors.margins: 1 }

    // entry: t 0 -> 1. Default: opacity follows t and the card lifts 10 px; Nothing: three steps, no lift
    property real t: 0
    opacity: nothing ? Math.ceil(t * 3) / 3 : t
    transform: Translate { y: card.nothing ? 0 : (1 - card.t) * 10 }
    Component.onCompleted: intro.start()
    SequentialAnimation {
        id: intro
        PauseAnimation { duration: Theme.dur(card.nothing ? 20 + card.order * 60 : 30 + card.order * 40) }
        NumberAnimation { target: card; property: "t"; to: 1; duration: Theme.dur(card.nothing ? 180 : 300)
                          easing.type: card.nothing ? Easing.Linear : Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
    }
}
