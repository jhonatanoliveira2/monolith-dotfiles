import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../core"
import "../services"
import "../components"

// Album art of the dashboard. Nothing theme: the cover as LEDs, converted once by monolith-dotmatrix into
// ~/.cache/monolith/dash/cover-<key>.png (the key covers the cover and the LED look), shown in a circle; until
// then, or without the converter, the original cover in the circle. Default theme: the original cover, in the
// same circle.
// Only local files are converted: a file:// cover, or the copy of a web cover the shell's Media service keeps
// (nothing is downloaded here).
Item {
    id: root
    property string source: ""
    property int size: 182
    readonly property string local: source.indexOf("file://") === 0 ? decodeURIComponent(source.slice(7))
        : /^https?:/.test(source) ? Media.coverDir + "/" + Qt.md5(source) + ".img" : ""
    readonly property string look: [size * 2, Nothing.ledShape].join("|")
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/monolith/dash"
    property string dots: ""            // the converted file, once it exists

    function convert() {
        dots = ""
        if (!Theme.nothing || !local) return
        conv.running = false
        conv.command = ["sh", "-c", `
            src=$1 out=$2 px=$3 shape=$4
            PATH="$PATH:$HOME/.local/bin"
            [ -s "$out" ] && { touch "$out"; echo "$out"; exit 0; }
            command -v monolith-dotmatrix >/dev/null 2>&1 || exit 3
            [ -r "$src" ] || exit 2
            mkdir -p "\${out%/*}" || exit 1
            find "\${out%/*}" -name 'cover-*.png' -mtime +30 -delete 2>/dev/null
            monolith-dotmatrix "$src" -o "$out.part.png" -r "\${px}x\${px}" --size 5 --spacing 2 --shape "$shape" \
                --lit f2f2f2 --off 2a2a2a --background 0d0d0d 2>/dev/null && mv -f "$out.part.png" "$out" && echo "$out"`,
            "sh", local, cacheDir + "/cover-" + Qt.md5(local + "|" + look) + ".png", String(size * 2), Nothing.ledShape]
        conv.running = true
    }
    onLocalChanged: convert()
    onLookChanged: convert()
    Connections { target: Theme; function onNothingChanged() { root.convert() } }
    Component.onCompleted: convert()
    Process {
        id: conv
        stdout: StdioCollector { onStreamFinished: { const f = text.trim(); if (f) root.dots = "file://" + f } }
    }

    // Nothing: the dots (or the original while they are made); default: the cover as it is; a circle in both
    ClippingRectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        CoverArt { anchors.fill: parent; size: root.size * 2; source: Theme.nothing ? (root.dots || root.source) : root.source }
    }
}
