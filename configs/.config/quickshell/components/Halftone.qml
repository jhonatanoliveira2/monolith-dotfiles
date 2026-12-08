import QtQuick
import "../core"

// Halftone corner (Nothing theme): a quarter-disc of dots that grow towards one corner of the item, as on the
// Nothing lock screen. One SVG, built once for the size and rasterised once by the scene graph (no Canvas, no
// repaint while the item stays the same size).
Item {
    id: ht
    property real pitch: 14
    property real maxDot: 9
    property color color: Theme.white
    property real strength: 0.16
    property string corner: "bottomRight"       // bottomRight | bottomLeft | topRight | topLeft
    visible: Theme.nothing
    opacity: strength

    readonly property string svg: {
        const w = Math.round(width), h = Math.round(height)
        if (w < 1 || h < 1) return ""
        const right = corner.indexOf("Right") >= 0, bottom = corner.indexOf("bottom") === 0
        const cx = right ? w : 0, cy = bottom ? h : 0, R = Math.min(w, h) * 1.05
        let s = "<svg xmlns='http://www.w3.org/2000/svg' width='" + w + "' height='" + h + "'><g fill='rgb("
            + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + "," + Math.round(color.b * 255) + ")'>"
        for (let y = pitch / 2; y < h; y += pitch)
            for (let x = pitch / 2; x < w; x += pitch) {
                const f = 1 - Math.hypot(x - cx, y - cy) / R
                if (f <= 0.04) continue
                s += "<circle cx='" + x + "' cy='" + y + "' r='" + (maxDot / 2 * Math.min(1, f * 1.5)).toFixed(2) + "'/>"
            }
        return s + "</g></svg>"
    }
    Image {
        anchors.fill: parent
        sourceSize: Qt.size(Math.round(ht.width), Math.round(ht.height))
        source: ht.visible && ht.svg ? "data:image/svg+xml;utf8," + encodeURIComponent(ht.svg) : ""
        cache: false
    }
}
