import QtQuick

// A static mask laid over a picture: a tile of `color` with a round hole per `pitch` (the picture shows as dots,
// the Nothing look), or with `grid`, a faint line on two sides of each cell (squares). One SVG tile, rasterised
// once and repeated by the scene graph: nothing is repainted. Used by the capture loupe and the clipboard thumbnails.
Image {
    property int pitch: 4
    property color color: "#000000"
    property bool grid: false
    fillMode: Image.Tile
    horizontalAlignment: Image.AlignLeft
    verticalAlignment: Image.AlignTop
    smooth: false
    readonly property string fill: "rgb(" + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + "," + Math.round(color.b * 255) + ")"
    source: {
        const z = Math.max(2, pitch), r = z / 2 - (z >= 6 ? 1 : 0.5)
        return "data:image/svg+xml;utf8," + encodeURIComponent(!grid
            ? "<svg xmlns='http://www.w3.org/2000/svg' width='" + z + "' height='" + z + "'><path fill-rule='evenodd' fill='" + fill + "' d='M0 0H" + z + "V" + z + "H0Z"
              + "M" + z / 2 + " " + (z / 2 - r) + "A" + r + " " + r + " 0 1 0 " + z / 2 + " " + (z / 2 + r) + "A" + r + " " + r + " 0 1 0 " + z / 2 + " " + (z / 2 - r) + "Z'/></svg>"
            : "<svg xmlns='http://www.w3.org/2000/svg' width='" + z + "' height='" + z + "'><rect x='" + (z - 1) + "' width='1' height='" + z
              + "' fill='" + fill + "' fill-opacity='0.35'/><rect y='" + (z - 1) + "' width='" + z + "' height='1' fill='" + fill + "' fill-opacity='0.35'/></svg>")
    }
}
