import QtQuick
import Quickshell.Widgets
import "../core"
import "../components"
import "../dash"
import "shot.js" as Shot

// The magnifier next to the pointer: the 13 x 13 frame pixels around it, enlarged, with the pointer's position
// and the colour under it on a pill. Nothing theme: each pixel a dot (a static mask tile with round holes over
// the enlarged pixels) in a circle ringed with LEDs. Default theme: square pixels with a fine grid in a square,
// the theme's line around it. Nothing repaints per frame: the enlarged frame is the overlay's image, moved; the
// colour comes from a 1 x 1 Canvas painted when the pointer reaches another pixel.
Item {
    id: lp
    property string source: ""               // file:// url of the frozen frame
    property real k: 1                       // frame pixels per layout pixel
    property real mx: 0
    property real my: 0
    property int iw: 1
    property int ih: 1
    readonly property int cells: 13
    readonly property int zoom: 11
    readonly property int px: Math.max(0, Math.min(iw - 1, Math.floor(mx * k)))
    readonly property int py: Math.max(0, Math.min(ih - 1, Math.floor(my * k)))
    readonly property string hex: picker.hex
    readonly property int side: cells * zoom
    width: 184
    height: side + 22 + 62

    // the colour under the pointer (hidden under the magnified view)
    Canvas {
        id: picker
        property string hex: "#000000"
        x: lp.width / 2; y: lp.side / 2
        width: 1; height: 1
        onImageLoaded: requestPaint()
        onPaint: {
            const g = getContext("2d")
            if (lp.source === "") return
            if (!isImageLoaded(lp.source)) { loadImage(lp.source); return }
            g.clearRect(0, 0, 1, 1)
            g.drawImage(lp.source, lp.px, lp.py, 1, 1, 0, 0, 1, 1)
            const d = g.getImageData(0, 0, 1, 1).data
            hex = Shot.hex(d[0], d[1], d[2])
        }
    }
    onPxChanged: picker.requestPaint()
    onPyChanged: picker.requestPaint()
    onSourceChanged: picker.requestPaint()

    ClippingRectangle {
        id: view
        x: (lp.width - lp.side) / 2; y: 11
        width: lp.side; height: lp.side
        radius: Theme.nothing ? width / 2 : 0
        color: Theme.nothing ? "#000000" : Theme.background
        Image {
            source: lp.source
            smooth: false
            cache: true
            width: lp.iw * lp.zoom; height: lp.ih * lp.zoom
            x: (Math.floor(lp.cells / 2) - lp.px) * lp.zoom
            y: (Math.floor(lp.cells / 2) - lp.py) * lp.zoom
        }
        // pixels as dots (black tile with a round hole) or as squares with a grid line on two sides
        DotMask { anchors.fill: parent; pitch: lp.zoom; grid: !Theme.nothing }
        // the pixel under the pointer
        Rectangle {
            readonly property int c: Math.floor(lp.cells / 2) * lp.zoom
            x: c - (Theme.nothing ? 2 : 1); y: c - (Theme.nothing ? 2 : 1)
            width: lp.zoom + (Theme.nothing ? 4 : 2); height: width
            radius: Theme.nothing ? width / 2 : 0
            color: "transparent"
            border.width: 1.5
            border.color: "#ffffff"
        }
    }
    // the rim: LEDs around the circle (Nothing), the theme's line around the square (default)
    LedRing {
        visible: Theme.nothing
        x: view.x - 9; y: view.y - 9
        width: lp.side + 18; height: width
        count: 52; dot: 3; value: 1
        litColor: Palettes.alpha("#ffffff", 0.7)
    }
    Rectangle {
        visible: !Theme.nothing
        x: view.x - 1; y: view.y - 1
        width: lp.side + 2; height: width
        color: "transparent"
        border.width: 1
        border.color: Theme.foreground
    }

    // position and colour
    Pill {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        height: 40
        pad: 16
        spacing: 10
        DotText {
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(lp.mx) + " · " + Math.round(lp.my)
            font.pixelSize: Theme.nothing ? 22 : 14
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 12; height: 12; radius: Theme.nothing ? 6 : 2
            color: lp.hex
            border.width: 1
            border.color: Theme.nothing ? Nothing.muted : Theme.line
        }
        Caption { anchors.verticalCenter: parent.verticalCenter; text: lp.hex; color: Theme.grayLight; font.capitalization: Font.MixedCase }
    }
}
