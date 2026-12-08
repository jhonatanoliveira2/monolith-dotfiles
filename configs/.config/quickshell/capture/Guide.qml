import QtQuick
import "../core"

// A guide line across the screen (the pointer's cross, the thirds of a selection): a row of dots in the Nothing
// theme (one 8 px SVG tile repeated by the scene graph, nothing repainted when it moves), a 1 px line otherwise.
Item {
    id: g
    property bool vertical: false
    property color color: Theme.white
    width: vertical ? 8 : 0
    height: vertical ? 0 : 8
    Image {
        visible: Theme.nothing
        anchors.fill: parent
        fillMode: Image.Tile
        horizontalAlignment: Image.AlignLeft
        verticalAlignment: Image.AlignTop
        smooth: false
        source: Theme.nothing ? "data:image/svg+xml;utf8," + encodeURIComponent(
            "<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'><circle cx='4' cy='4' r='1.2' fill='rgb("
            + Math.round(g.color.r * 255) + "," + Math.round(g.color.g * 255) + "," + Math.round(g.color.b * 255) + ")'/></svg>") : ""
    }
    Rectangle {
        visible: !Theme.nothing
        x: g.vertical ? 4 : 0; y: g.vertical ? 0 : 4
        width: g.vertical ? 1 : parent.width
        height: g.vertical ? parent.height : 1
        color: g.color
    }
}
