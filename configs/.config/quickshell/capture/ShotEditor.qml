import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../core"
import "../services"
import "../components"
import "../dash"
import "shot.js" as Shot

// Marks on a screenshot (Capture.openEditor: from the card, or E in the overlay). The picture sits in a frame
// like the overlay's selection; tools on a pill: pen, arrow, rectangle, pixelate, text (P A R B T); inks red,
// white, black, grey (1-4: they are part of the picture, so red is allowed in both themes); three thicknesses
// ([ ]); Ctrl+Z undoes. Enter or Ctrl+S bakes the marks into the file (grabToImage at the picture's own size)
// and copies it; Esc drops them. Marks live in picture pixels, so the saved file is not scaled.
PanelWindow {
    id: win
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "qs-capture"

    readonly property var hotkeys: [Qt.Key_P, Qt.Key_A, Qt.Key_R, Qt.Key_B, Qt.Key_T]
    property int tool: 0
    property int ink: 0
    property int size: 1
    property var marks: []      // { k: pen, c, w, pts } | { k: arrow|rect|blur, c, w, x1, y1, x2, y2 } | { k: text, c, s, x, y, t }
    property var live: null     // the mark being drawn
    property bool saving: false
    readonly property real fit: Math.min(1, (width - 200) / Math.max(1, img.implicitWidth), (height - 300) / Math.max(1, img.implicitHeight))
    readonly property real w: Shot.sizes[size] / Math.max(0.05, fit)      // a thickness that looks the same at any zoom

    function close() { Capture.closeEditor() }
    function commitWord() {
        if (!typing.visible) return
        if (typing.text.trim() !== "")
            marks = marks.concat([{ k: "text", c: Shot.inks[ink], s: typing.font.pixelSize, x: typing.x, y: typing.y, t: typing.text }])
        typing.visible = false
        keys.forceActiveFocus()
    }
    function save() {
        if (saving) return
        commitWord()
        if (marks.length === 0) { Capture.editorSaved(Capture.editPath); return }
        saving = true
        canvas.grabToImage(r => {
            win.saving = false
            if (r.saveToFile(Capture.editPath)) Capture.editorSaved(Capture.editPath)
        }, Qt.size(img.implicitWidth, img.implicitHeight))
    }

    Rectangle { anchors.fill: parent; color: Palettes.alpha(Theme.nothing ? "#000000" : Theme.p.background, 0.94) }
    DotGrid { anchors.fill: parent; pitch: 32; strength: 0.08 }

    Item {
        id: frame
        width: img.implicitWidth * win.fit
        height: img.implicitHeight * win.fit
        x: Math.round((win.width - width) / 2)
        y: Math.round(120 + (win.height - 300 - height) / 2)

        Item {
            id: canvas
            width: img.implicitWidth
            height: img.implicitHeight
            scale: win.fit
            transformOrigin: Item.TopLeft
            Image {
                id: img
                source: Capture.editPath !== "" ? "file://" + Capture.editPath : ""
                cache: false
                smooth: true
                mipmap: true
            }
            Repeater { model: win.marks; Mark { required property var modelData; m: modelData; src: img } }
            Repeater { model: win.live ? [win.live] : []; Mark { required property var modelData; m: modelData; src: img } }
            TextInput {
                id: typing
                visible: false
                font.family: Theme.fontSans
                font.pixelSize: win.w * 6
                font.weight: Font.DemiBold
                color: Shot.inks[win.ink]
                onAccepted: win.commitWord()
                Keys.onEscapePressed: { visible = false; keys.forceActiveFocus() }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: win.tool === 4 ? Qt.IBeamCursor : Qt.CrossCursor
                onPressed: e => {
                    win.commitWord()
                    const c = Shot.inks[win.ink]
                    if (win.tool === 0) win.live = { k: "pen", c: c, w: win.w, pts: [Qt.point(e.x, e.y)] }
                    else if (win.tool === 4) {
                        typing.text = ""
                        typing.x = e.x
                        typing.y = e.y - typing.height / 2
                        typing.visible = true
                        typing.forceActiveFocus()
                    } else win.live = { k: Shot.tools[win.tool], c: c, w: win.w, x1: e.x, y1: e.y, x2: e.x, y2: e.y }
                }
                onPositionChanged: e => {
                    const l = win.live
                    if (!l) return
                    if (l.k === "pen") win.live = Object.assign({}, l, { pts: l.pts.concat([Qt.point(e.x, e.y)]) })
                    else win.live = Object.assign({}, l, { x2: e.x, y2: e.y })
                }
                onReleased: {
                    const l = win.live
                    win.live = null
                    if (l && (l.k === "pen" ? l.pts.length > 1 : Math.hypot(l.x2 - l.x1, l.y2 - l.y1) > 4))
                        win.marks = win.marks.concat([l])
                }
            }
        }

        // frame and corner marks, as the overlay's selection
        Rectangle { anchors.fill: parent; anchors.margins: -1; color: "transparent"; border.width: 1; border.color: Theme.nothing ? Nothing.muted : Theme.line }
        Repeater {
            model: 4
            Rectangle {
                required property int index
                readonly property int s: Theme.nothing ? 11 : 8
                x: (index % 2 ? frame.width : 0) - s / 2
                y: (index > 1 ? frame.height : 0) - s / 2
                width: s; height: s
                radius: Theme.nothing ? s / 2 : 0
                color: Theme.nothing ? "#ffffff" : Theme.foreground
            }
        }
        Item {
            y: -height - 16
            width: parent.width
            height: edDims.height
            Caption { x: 2; anchors.bottom: parent.bottom; text: Strings.t("edTitle") + " · " + Strings.t(["edPen", "edArrow", "edRect", "edBlur", "edText"][win.tool]); color: Theme.white }
            Row {
                anchors.right: parent.right
                spacing: 14
                Caption { anchors.bottom: parent.bottom; text: win.marks.length + " " + Strings.t(win.marks.length === 1 ? "edMark" : "edMarks") }
                DotText { id: edDims; text: img.implicitWidth + "×" + img.implicitHeight; font.pixelSize: Theme.nothing ? 30 : 18 }
            }
        }
    }

    // tools, inks, thickness; keys under them
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        spacing: 10
        Pill {
            anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
                model: ["edPen", "edArrow", "edRect", "edBlur", "edText"]
                Chip {
                    required property string modelData
                    required property int index
                    text: Strings.t(modelData)
                    on: win.tool === index
                    onClicked: { win.commitWord(); win.tool = index }
                }
            }
            Sep {}
            Repeater {
                model: Shot.inks
                Item {
                    required property string modelData
                    required property int index
                    width: 30; height: 36
                    Rectangle {
                        anchors.centerIn: parent
                        width: 26; height: 26; radius: Theme.nothing ? 13 : 4
                        color: "transparent"
                        border.width: 1.5
                        border.color: index === win.ink ? (Theme.nothing ? "#ffffff" : Theme.accent) : "transparent"
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 16; height: 16; radius: Theme.nothing ? 8 : 2
                        color: modelData
                        border.width: 1
                        border.color: Theme.nothing ? Nothing.muted : Theme.line
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.ink = index }
                }
            }
            Sep {}
            Repeater {
                model: Shot.sizes
                Item {
                    required property int modelData
                    required property int index
                    width: 26; height: 36
                    Rectangle {
                        anchors.centerIn: parent
                        width: modelData + 4; height: width
                        radius: Theme.nothing ? width / 2 : 1
                        color: index === win.size ? Theme.white : Theme.grayMid
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.size = index }
                }
            }
            Item { width: 6; height: 36 }
        }
        Pill {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 34
            pad: 20
            spacing: 22
            Repeater {
                model: ["edHintTool", "edHintInk", "edHintSize", "edHintUndo", "edHintSave", "edHintEsc"]
                Caption { required property string modelData; text: Strings.t(modelData); font.pixelSize: 10 }
            }
        }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        z: -1
        Keys.onPressed: e => {
            const t = win.hotkeys.indexOf(e.key), ctrl = e.modifiers & Qt.ControlModifier
            if (e.key === Qt.Key_Escape) win.close()
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || (e.key === Qt.Key_S && ctrl)) win.save()
            else if (e.key === Qt.Key_Z && ctrl) win.marks = win.marks.slice(0, -1)
            else if (t >= 0 && !ctrl) win.tool = t
            else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_4) win.ink = e.key - Qt.Key_1
            else if (e.key === Qt.Key_BracketLeft) win.size = Math.max(0, win.size - 1)
            else if (e.key === Qt.Key_BracketRight) win.size = Math.min(Shot.sizes.length - 1, win.size + 1)
            else return
            e.accepted = true
        }
    }

    component Sep: Item {
        width: 14; height: 36
        Rectangle { anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: Theme.grayMid }
    }

    // one mark, in picture pixels
    component Mark: Item {
        id: mk
        property var m
        property Item src: null
        readonly property real x0: Math.min(m.x1, m.x2)
        readonly property real y0: Math.min(m.y1, m.y2)
        readonly property real w0: Math.abs(m.x2 - m.x1)
        readonly property real h0: Math.abs(m.y2 - m.y1)
        Loader { sourceComponent: ({ pen: penC, arrow: arrowC, rect: rectC, blur: blurC, text: textC })[mk.m.k] }
        Component {
            id: penC
            Shape {
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: mk.m.c; strokeWidth: mk.m.w; fillColor: "transparent"
                    capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                    PathPolyline { path: mk.m.pts }
                }
            }
        }
        Component {
            id: arrowC
            Shape {
                id: ar
                // the head: a triangle 4 thicknesses long; the shaft stops at its base
                readonly property real a: Math.atan2(mk.m.y2 - mk.m.y1, mk.m.x2 - mk.m.x1)
                readonly property real hl: mk.m.w * 4
                readonly property point base: Qt.point(mk.m.x2 - Math.cos(a) * hl * 0.8, mk.m.y2 - Math.sin(a) * hl * 0.8)
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: mk.m.c; strokeWidth: mk.m.w; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathPolyline { path: [Qt.point(mk.m.x1, mk.m.y1), ar.base] }
                }
                ShapePath {
                    strokeColor: "transparent"; fillColor: mk.m.c
                    PathPolyline {
                        path: [Qt.point(mk.m.x2, mk.m.y2),
                               Qt.point(mk.m.x2 - Math.cos(ar.a - 0.45) * ar.hl, mk.m.y2 - Math.sin(ar.a - 0.45) * ar.hl),
                               Qt.point(mk.m.x2 - Math.cos(ar.a + 0.45) * ar.hl, mk.m.y2 - Math.sin(ar.a + 0.45) * ar.hl),
                               Qt.point(mk.m.x2, mk.m.y2)]
                    }
                }
            }
        }
        Component {
            id: rectC
            Rectangle {
                x: mk.x0 - mk.m.w / 2; y: mk.y0 - mk.m.w / 2
                width: mk.w0 + mk.m.w; height: mk.h0 + mk.m.w
                color: "transparent"
                border.width: mk.m.w; border.color: mk.m.c
            }
        }
        // pixelate: the area drawn from a texture a few pixels across (passwords, faces, addresses)
        Component {
            id: blurC
            ShaderEffectSource {
                readonly property real px: Math.max(6, mk.m.w * 3)
                x: mk.x0; y: mk.y0; width: mk.w0; height: mk.h0
                sourceItem: mk.src
                sourceRect: Qt.rect(mk.x0, mk.y0, mk.w0, mk.h0)
                textureSize: Qt.size(Math.max(1, Math.ceil(mk.w0 / px)), Math.max(1, Math.ceil(mk.h0 / px)))
                smooth: false
            }
        }
        Component {
            id: textC
            Text {
                textFormat: Text.PlainText
                x: mk.m.x; y: mk.m.y
                text: mk.m.t
                font.family: Theme.fontSans; font.pixelSize: mk.m.s; font.weight: Font.DemiBold
                color: mk.m.c
                style: Text.Outline
                styleColor: Qt.colorEqual(mk.m.c, "#000000") ? "#ffffff" : "#000000"
            }
        }
    }
}
