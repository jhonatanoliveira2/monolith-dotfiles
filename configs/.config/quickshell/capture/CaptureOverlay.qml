import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../services"
import "../components"
import "../dash"
import "shot.js" as Shot

// The capture overlay (services/Capture.qml opens it on the focused monitor, over the frame it froze).
// Modes on a pill at the bottom (Tab / Shift+Tab): region (drag), window (hover highlights a window of the
// workspace, a click captures it), screen (a click captures), record (drag a region, or Enter for the screen).
// Outside the selection is dimmed; the selection has a thin border with marks at the corners and its size; guide
// lines cross the screen at the pointer, and the loupe magnifies the pixels under it.
// Keys: Enter captures, E captures and opens the editor, C copies the colour under the loupe, T cycles the
// timer (0 / 3 / 10 s), Space picks window mode, Esc (or a right click) cancels.
// Without a timer the frozen frame itself is cropped (an Image limited to the selection, grabbed at its own size
// in frame pixels, so nothing is scaled); with a timer, or with Settings > Capture > freeze off, the live screen
// is captured after the overlay has gone (Capture.fire).
PanelWindow {
    id: win
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "qs-capture"

    readonly property string src: Capture.frame !== "" ? "file://" + Capture.frame : ""
    readonly property bool frozen: Settings.captureFreeze
    readonly property int iw: frameImg.sourceSize.width
    readonly property int ih: frameImg.sourceSize.height
    readonly property real k: iw > 0 && width > 0 ? iw / width : 1
    onKChanged: Capture.frameScale = k

    property real mx: width / 2
    property real my: height / 2
    property var drag: ({ x: 0, y: 0, width: 0, height: 0 })
    property bool saving: false
    readonly property var full: ({ x: 0, y: 0, width: win.width, height: win.height })
    readonly property var hover: Capture.mode === 1 ? Shot.hitWindow(Capture.wins, mx, my) : null
    readonly property bool hasDrag: drag.width > 2 && drag.height > 2
    // what Enter would capture
    readonly property var sel: Capture.mode === 2 ? full
        : Capture.mode === 1 ? (hover || ({ x: 0, y: 0, width: 0, height: 0 }))
        : Capture.mode === 3 && !hasDrag ? full
        : drag
    readonly property bool selFull: sel.width >= width && sel.height >= height
    readonly property bool rec: Capture.mode === 3

    function fire(edit) {
        if (saving) return
        const r = sel.width > 2 && sel.height > 2 ? sel : full
        const isFull = r.width >= width && r.height >= height
        const address = Capture.mode === 1 && hover ? hover.address : ""     // monolith-shots files it by this window
        if (rec) { Capture.fire(r, true, isFull, false); return }
        if (Shot.delays[Capture.delay] > 0 || !frozen || iw <= 0) { Capture.fire(r, false, isFull, edit, address); return }
        saving = true
        const c = Shot.cropPixels(r, k, iw, ih)
        Capture.reserve(path => {
            if (path === "") { saving = false; Capture.fire(r, false, isFull, edit, address); return }
            cropper.job = { path: path, rect: r, crop: c, edit: edit, address: address }
            cropImg.source = ""
            cropImg.sourceClipRect = Qt.rect(c.x, c.y, c.width, c.height)
            cropImg.source = win.src
        }, r, isFull, address)
    }

    // the crop, behind the frame: grabbed at its own size once it has loaded
    Item {
        id: cropper
        property var job: null
        width: cropImg.width; height: cropImg.height
        Image {
            id: cropImg
            width: cropper.job ? cropper.job.crop.width : 1
            height: cropper.job ? cropper.job.crop.height : 1
            smooth: false
            cache: false
            onStatusChanged: if (status === Image.Ready && cropper.job) Qt.callLater(cropper.grab)
        }
        function grab() {
            const j = job
            if (!j) return
            job = null
            cropper.grabToImage(res => {
                const ok = res.saveToFile(j.path)
                win.saving = false
                if (!ok) { Capture.fire(j.rect, false, false, j.edit, j.address); return }
                Capture.close()
                Capture.saved(j.path, j.rect, j.crop.width, j.crop.height, j.edit)
            }, Qt.size(j.crop.width, j.crop.height))
        }
    }

    Image {
        id: frameImg
        anchors.fill: parent
        source: win.src
        visible: win.frozen
        smooth: true
        cache: true
    }

    // dimmed outside the selection (lightly while there is none)
    Item {
        anchors.fill: parent
        readonly property color c: Palettes.alpha(Theme.nothing ? "#000000" : Theme.p.background, win.sel.width > 0 ? 0.6 : 0.3)
        readonly property var r: win.sel.width > 0 ? win.sel : ({ x: 0, y: 0, width: 0, height: 0 })
        Rectangle { width: parent.width; height: parent.r.y; color: parent.c }
        Rectangle { y: parent.r.y + parent.r.height; width: parent.width; height: parent.height - y; color: parent.c }
        Rectangle { y: parent.r.y; width: parent.r.x; height: parent.r.height; color: parent.c }
        Rectangle { x: parent.r.x + parent.r.width; y: parent.r.y; width: parent.width - x; height: parent.r.height; color: parent.c }
    }

    // guide lines through the pointer
    Guide { y: Math.round(win.my) - 4; width: win.width; opacity: 0.45; visible: Capture.mode !== 2 }
    Guide { x: Math.round(win.mx) - 4; height: win.height; vertical: true; opacity: 0.45; visible: Capture.mode !== 2 }

    // the selection: 1 px border, dots (Nothing) or squares (default) at the corners, mode and size above
    Item {
        id: frameSel
        visible: win.sel.width > 0
        x: win.sel.x; y: win.sel.y
        width: win.sel.width; height: win.sel.height
        readonly property color ink: win.rec ? Capture.recColor : (Theme.nothing ? "#ffffff" : Theme.foreground)
        Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: frameSel.ink }
        Repeater {
            model: 4
            Rectangle {
                required property int index
                readonly property int s: Theme.nothing ? 11 : 8
                x: (index % 2 ? frameSel.width : 0) - s / 2
                y: (index > 1 ? frameSel.height : 0) - s / 2
                width: s; height: s
                radius: Theme.nothing ? s / 2 : 0
                color: frameSel.ink
            }
        }
        Item {
            readonly property bool inside: frameSel.y < 64 || win.selFull
            // the whole screen: inside, clear of the bar
            readonly property int padL: win.selFull ? 24 + (Settings.barPosition === "left" ? Theme.barThickness : Theme.frameEdge) : 2
            readonly property int padR: win.selFull ? 24 + (Settings.barPosition === "right" ? Theme.barThickness : Theme.frameEdge) : 2
            readonly property int padT: win.selFull ? 24 + (Settings.barPosition === "top" ? Theme.barThickness : Theme.frameEdge) : 18
            x: padL
            y: inside ? padT : -height - 14
            width: parent.width - padL - padR
            height: dims.height
            Row {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                spacing: 8
                Rectangle {
                    visible: win.rec
                    anchors.verticalCenter: parent.verticalCenter
                    width: 9; height: 9; radius: Theme.nothing ? 4.5 : 1
                    color: Capture.recColor
                }
                Caption { text: Strings.t(["capRegion", "capWindow", "capScreen", "capRecord"][Capture.mode]); color: Theme.white }
                Caption { visible: Capture.mode === 1 && win.hover !== null; text: win.hover ? win.hover.cls : ""; width: Math.min(implicitWidth, 260) }
            }
            DotText {
                id: dims
                anchors.right: parent.right
                text: Math.round(win.sel.width * win.k) + "×" + Math.round(win.sel.height * win.k)
                font.pixelSize: Theme.nothing ? 30 : 18
                color: Theme.white
            }
        }
    }

    Loupe {
        id: loupe
        visible: win.src !== "" && Capture.mode !== 2
        source: win.src
        k: win.k; iw: win.iw; ih: win.ih
        mx: win.mx; my: win.my
        x: win.mx + 28 + width > win.width ? win.mx - 28 - width : win.mx + 28
        y: win.my + 28 + height > win.height ? win.my - 28 - height : win.my + 28
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.CrossCursor
        property real fx: 0
        property real fy: 0
        onPositionChanged: e => {
            win.mx = e.x; win.my = e.y
            if (pressed && (Capture.mode === 0 || Capture.mode === 3)) win.drag = Shot.rectFrom(fx, fy, e.x, e.y)
        }
        onPressed: e => {
            if (e.button === Qt.RightButton) { Capture.close(); return }
            if (Capture.mode === 1) { if (win.hover) win.fire(false); return }
            if (Capture.mode === 2) { win.fire(false); return }
            fx = e.x; fy = e.y
            win.drag = Shot.rectFrom(e.x, e.y, e.x, e.y)
        }
        onReleased: if (!win.hasDrag) win.drag = Shot.rectFrom(0, 0, 0, 0)
    }

    // modes and timer, and the keys under them
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        spacing: 10
        Pill {
            anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
                model: ["capRegion", "capWindow", "capScreen", "capRecord"]
                Chip {
                    required property string modelData
                    required property int index
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    text: Strings.t(modelData)
                    on: Capture.mode === index
                    dot: index === 3
                    onClicked: Capture.mode = index
                }
            }
            Item {
                width: 14; height: 36
                Rectangle { anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: Theme.grayMid }
            }
            Chip {
                text: Capture.delay > 0 ? Shot.delays[Capture.delay] + " s" : Strings.t("capTimer")
                on: Capture.delay > 0
                onClicked: Capture.delay = Shot.nextIndex(Capture.delay, Shot.delays.length, 1)
            }
        }
        Pill {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 34
            pad: 20
            spacing: 22
            Repeater {
                model: ["capHintDrag", "capHintSpace", "capHintTab", "capHintTimer", "capHintEnter", "capHintEdit", "capHintColor", "capHintEsc"]
                Caption { required property string modelData; text: Strings.t(modelData); font.pixelSize: 10 }
            }
        }
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier
            if (e.key === Qt.Key_Escape) Capture.close()
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.fire(false)
            else if (e.key === Qt.Key_E && !win.rec) win.fire(true)
            else if (e.key === Qt.Key_C && !ctrl) Capture.copyColor(loupe.hex)
            else if (e.key === Qt.Key_Space) Capture.mode = 1
            else if (e.key === Qt.Key_Tab) Capture.mode = Shot.nextIndex(Capture.mode, 4, 1)
            else if (e.key === Qt.Key_Backtab) Capture.mode = Shot.nextIndex(Capture.mode, 4, -1)
            else if (e.key === Qt.Key_T) Capture.delay = Shot.nextIndex(Capture.delay, Shot.delays.length, 1)
            else return
            e.accepted = true
        }
    }
    Component.onCompleted: Capture.frameScale = k
}
