import QtQuick
import Quickshell
import Quickshell.Widgets
import "../core"
import "../services"
import "../components"
import "../capture"
import "../dash"
import "clip.js" as Clip

// Clipboard history (Super+V; services/Clipboard.qml). The launcher's overlay (same size and place, a drawer of the
// frame with the frame bar), one column: search + filter chips, one low row per entry (type icon, colour swatch or
// thumbnail, one line of content, type / size / age, pin mark, index), a one-line key footer and a discreet count.
// Preview without a side panel: once the arrows rest (130 ms), the selected row grows inline: up to 6 lines of its
// text or a larger thumbnail. Lighter than a floating preview (no second surface, nothing to place or keep in
// sync) and the eye stays on the list. Only that row's text is decoded (cliphist decode | head -c 4000), and images
// only for rows on screen (cacheBuffer 0).
// Enter pastes (copies, then Ctrl+V into the window that had the focus), Shift+Enter only copies, Ctrl+P pins,
// Del deletes (twice for a pinned entry), Ctrl+Del clears what is not pinned (Enter confirms), Tab / Shift+Tab
// change the filter. Click = Enter; right click opens the actions.
Overlay {
    id: win
    name: "clipboard"
    cardWidth: 680
    escCloses: !ctx.visible && armed === ""
    readonly property int rowH: 48
    readonly property int maxRows: 8
    readonly property int reserve: 132               // room kept for the grown row once the list is full
    readonly property int textX: 58                  // where a row's text starts
    property string query: ""
    property int filter: 0
    property int sel: 0
    property int settled: -1                         // the row whose preview shows (after the arrows rest)
    property string armed: ""                        // "" | "clear" | "pin:<key>": waiting for a second key
    readonly property real now: Date.now()
    readonly property bool nothing: Theme.nothing
    readonly property bool en: Settings.language === "en"

    readonly property var view: Clipboard.entries.filter(e => Clip.matches(e, Clip.filters[filter], query))
    readonly property var cur: sel >= 0 && sel < view.length ? view[sel] : null
    readonly property bool expanded: cur !== null && settled === sel
    readonly property bool textual: cur !== null && cur.kind !== "image" && cur.kind !== "color"
    // the selected entry's text: decoded in full once it settles, cliphist's one-line preview until then
    property string full: ""
    property string fullKey: ""
    readonly property string body: cur ? (fullKey === cur.key ? full : cur.preview) : ""
    readonly property int curExtra: !expanded || !cur ? 0 : cur.kind === "image" ? 120 : textual ? Math.max(0, measure.implicitHeight - oneLine.implicitHeight) : 0
    readonly property int rows: Math.min(view.length, maxRows)
    readonly property int listH: view.length === 0 ? 84 : rows * rowH + (view.length >= maxRows ? reserve : curExtra)
    cardHeight: 14 + 44 + 10 + listH + 8 + 28 + 6

    // keep the same entry selected when the list changes (a pin moves it to the top); a new search / filter starts on top
    property string selKey: ""
    property string selPreview: ""
    property string seenQuery: ""
    property int seenFilter: 0
    onViewChanged: {
        const reset = query !== seenQuery || filter !== seenFilter
        seenQuery = query; seenFilter = filter
        let i = reset ? 0 : view.findIndex(e => e.key === selKey)
        if (i < 0) i = view.findIndex(e => e.preview === selPreview)
        if (i < 0) i = Math.min(sel, view.length - 1)
        select(Math.max(0, i))
    }
    function select(i) {
        if (i !== sel) { settled = -1; armed = "" }
        sel = i
        selKey = view[i] ? view[i].key : ""
        selPreview = view[i] ? view[i].preview : ""
        settle.restart()
    }
    function step(n) { if (view.length) select(((sel + n) % view.length + view.length) % view.length) }
    Timer {
        id: settle
        interval: 130
        onTriggered: {
            win.settled = win.sel
            const e = win.cur
            if (e && win.textual && win.fullKey !== e.key)
                Clipboard.fullText(e, t => { if (win && win.cur && win.cur.key === e.key) { win.full = t.replace(/\s+$/, ""); win.fullKey = e.key } })
        }
    }

    function kindLabel(k) { return Strings.t({ text: "ckText", code: "ckCode", link: "ckLink", color: "ckColor", image: "ckImage", file: "ckFile" }[k] || "ckText") }
    function glyph(k) { return Theme.g({ text: 0xf036, code: 0xf121, link: 0xf0c1, file: 0xf15b, image: 0xf03e, color: 0xf53f }[k] || 0xf036) }
    function pad2(n) { return n < 9 ? "0" + (n + 1) : String(n + 1) }

    function paste(e, really) { if (e) Clipboard.copy(e, really) }
    function del(e) {
        if (!e) return
        if (e.pinned && armed !== "pin:" + e.pin) { armed = "pin:" + e.pin; return }
        armed = ""
        Clipboard.remove(e)
    }
    readonly property int unpinned: Clipboard.entries.filter(e => !e.pinned).length
    function confirmClear() { armed = ""; Clipboard.wipe() }

    Component.onCompleted: {
        input.forceActiveFocus()
        if (Quickshell.env("MONOLITH_CLIP_DEBUG"))
            Qt.callLater(() => console.info("[clip] open:", Date.now() - Clipboard.openedAt, "ms,", Clipboard.count, "entries"))
    }

    // hidden: how tall the grown row's text is (same font and width as the row's)
    Txt { id: measure; visible: false; width: list.width - win.textX - 60; text: win.textual ? win.body : ""; wrapMode: Text.WrapAnywhere
          maximumLineCount: 6; font.bold: false; font.family: win.cur && win.cur.kind === "code" ? Theme.font : Theme.fontSans; font.pixelSize: Theme.fontSize + 1 }
    Txt { id: oneLine; visible: false; text: "Ag"; font.bold: false; font.family: Theme.fontSans; font.pixelSize: Theme.fontSize + 1 }

    // ── search + filter chips ──
    Rectangle {
        id: box
        x: 14; y: 14; width: parent.width - 28; height: 44
        color: "transparent"; border.width: 1; border.color: input.activeFocus ? Theme.white : Theme.line; radius: win.nothing ? height / 2 : 6
        Txt { id: mag; x: 14; height: parent.height; text: win.nothing ? "" : Theme.g(0xf002); color: Theme.grayMid; font.pixelSize: 15
              width: win.nothing ? 10 : implicitWidth
              PulseLed { visible: win.nothing; x: 4; anchors.verticalCenter: parent.verticalCenter; active: input.activeFocus } }
        Row {
            id: chips
            anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
            spacing: 2
            Repeater {
                model: Clip.filters
                Chip {
                    required property int index
                    height: 30; pad: 20
                    text: Strings.t(["clAll", "clText", "clLinks", "clImages", "clPinned"][index])
                    on: win.filter === index
                    onClicked: { win.filter = index; input.forceActiveFocus() }
                }
            }
        }
        TextInput {
            id: input
            anchors { left: mag.right; leftMargin: 12; right: chips.left; rightMargin: 10; top: parent.top; bottom: parent.bottom }
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.white; font.family: Theme.fontSans; font.pixelSize: Theme.fontSize + 3
            clip: true
            onTextChanged: win.query = text
            Keys.onPressed: e => {
                const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier
                const enter = e.key === Qt.Key_Return || e.key === Qt.Key_Enter
                if (ctx.visible) {
                    if (e.key === Qt.Key_Down) ctx.step(1)
                    else if (e.key === Qt.Key_Up) ctx.step(-1)
                    else if (enter) ctx.run(ctx.sel)
                    else if (e.key === Qt.Key_Escape) ctx.visible = false
                    e.accepted = true
                    return
                }
                if (win.armed === "clear") {
                    if (enter) win.confirmClear()
                    else win.armed = ""
                    e.accepted = true
                    return
                }
                if (e.key === Qt.Key_Escape && win.armed !== "") { win.armed = ""; e.accepted = true; return }
                if (e.key !== Qt.Key_Delete) win.armed = ""
                if (e.key === Qt.Key_Down) win.step(1)
                else if (e.key === Qt.Key_Up) win.step(-1)
                else if (e.key === Qt.Key_PageDown) win.step(win.maxRows)
                else if (e.key === Qt.Key_PageUp) win.step(-win.maxRows)
                else if (e.key === Qt.Key_Tab) win.filter = (win.filter + 1) % Clip.filters.length
                else if (e.key === Qt.Key_Backtab) win.filter = (win.filter + Clip.filters.length - 1) % Clip.filters.length
                else if (enter) win.paste(win.cur, !shift)
                else if (ctrl && e.key === Qt.Key_P) Clipboard.togglePin(win.cur)
                else if (e.key === Qt.Key_Delete && ctrl) { if (win.unpinned > 0) win.armed = "clear" }
                else if (e.key === Qt.Key_Delete && (input.text === "" || shift || input.cursorPosition === input.text.length)) win.del(win.cur)
                else return
                e.accepted = true
            }
            Txt { visible: input.text === ""; anchors.fill: parent; text: win.nothing ? Strings.t("clSearch").toUpperCase() : Strings.t("clSearch")
                  color: Theme.grayMid; font.bold: false; font.pixelSize: Theme.fontSize + 1; font.letterSpacing: win.nothing ? 1.5 : 0 }
        }
    }

    // ── the list ──
    ListView {
        id: list
        x: 14; y: box.y + box.height + 10
        width: parent.width - 28; height: win.listH
        clip: true
        model: win.view
        currentIndex: win.sel
        cacheBuffer: 0                                  // thumbnails only for the rows on screen
        boundsBehavior: Flickable.StopAtBounds
        highlight: Item {}
        highlightMoveDuration: Theme.dur(120)
        highlightResizeDuration: Theme.dur(120)
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: height
        WheelHandler {
            property real acc: 0
            onWheel: e => {
                acc += e.angleDelta.y
                while (Math.abs(acc) >= 120) { win.step(acc > 0 ? -1 : 1); acc -= acc > 0 ? 120 : -120 }
            }
        }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property var e: modelData
            readonly property bool current: index === win.sel
            readonly property bool grown: current && win.expanded
            readonly property string color_: e.kind === "color" ? Clip.colorOf(e.preview) : ""
            readonly property string thumb: e.kind === "image" ? Clipboard.thumb(e) : ""
            readonly property color ink: current && win.nothing ? "#000000" : current ? Theme.white : Theme.foreground
            readonly property color dim: current && win.nothing ? "#5a5a5a" : Theme.grayMid
            width: list.width
            height: win.rowH + (grown ? win.curExtra : 0)
            Behavior on height { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                radius: win.nothing ? Math.min(height / 2, 24) : 6
                color: row.current ? (win.nothing ? "#ffffff" : Theme.selected) : ma.containsMouse ? Theme.hover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
            }
            // type icon: a glyph, the colour itself, or the image (in dots, Nothing theme)
            ClippingRectangle {
                id: icon
                x: 8; y: (win.rowH - height) / 2
                width: 34; height: 34
                radius: win.nothing ? 17 : 6
                color: row.color_ !== "" ? row.color_ : win.nothing ? "#141414" : Theme.hover
                border.width: row.color_ !== "" ? 1 : 0
                border.color: Theme.nothing ? Nothing.line : Theme.line
                Txt {
                    visible: row.color_ === "" && thumbImg.status !== Image.Ready
                    anchors.centerIn: parent
                    text: win.glyph(row.e.kind)
                    color: win.nothing ? "#ffffff" : Theme.grayLight
                    font.pixelSize: 14
                }
                Image {
                    id: thumbImg
                    anchors.fill: parent
                    visible: status === Image.Ready
                    source: row.thumb !== "" ? "file://" + row.thumb : ""
                    sourceSize: Qt.size(68, 68)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                DotMask { anchors.fill: parent; visible: win.nothing && thumbImg.visible; pitch: 3; color: "#000000" }
            }
            Column {
                x: win.textX; y: 7
                width: parent.width - win.textX - 60
                spacing: 2
                Text {
                    readonly property var im: row.e.kind === "image" ? Clip.imageInfo(row.e.preview) : null
                    width: parent.width
                    text: im ? im.w + "×" + im.h : row.grown && win.textual ? win.body : row.e.preview
                    color: row.ink
                    font.family: row.e.kind === "code" ? Theme.font : Theme.fontSans
                    font.pixelSize: Theme.fontSize + 1
                    wrapMode: row.grown && win.textual ? Text.WrapAnywhere : Text.NoWrap
                    maximumLineCount: row.grown && win.textual ? 6 : 1
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                Caption {
                    width: parent.width
                    text: [win.kindLabel(row.e.kind)].concat(Clip.meta(row.e, win.now, win.en ? "en" : "pt")).join("  ·  ")
                    color: row.dim
                    font.pixelSize: 10
                }
                // the grown image: larger, on a dark plate (in dots, Nothing theme)
                Item { width: 1; height: 6; visible: row.grown && row.e.kind === "image" }
                ClippingRectangle {
                    visible: row.grown && row.e.kind === "image"
                    width: Math.min(parent.width, 300); height: 108
                    radius: win.nothing ? 14 : 6
                    color: win.nothing ? "#000000" : Theme.hover
                    Image {
                        id: big
                        anchors.fill: parent
                        source: parent.visible && row.thumb !== "" ? "file://" + row.thumb : ""
                        sourceSize: Qt.size(600, 216)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    DotMask { anchors.fill: parent; visible: win.nothing && big.status === Image.Ready; pitch: 3; color: "#000000" }
                }
            }
            // pin mark + index
            Row {
                anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: (win.rowH - height) / 2 }
                spacing: 8
                Txt {
                    visible: row.e.pinned
                    anchors.verticalCenter: parent.verticalCenter
                    text: Theme.g(0xf08d); color: row.current && win.nothing ? "#000000" : Theme.white; font.pixelSize: 12
                }
                DotText {
                    visible: win.nothing
                    text: win.pad2(row.index)
                    color: row.current ? "#000000" : Theme.grayMid
                    opacity: row.current ? 1 : 0.6
                    font.pixelSize: 20
                }
                Txt {
                    visible: !win.nothing
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(row.index + 1); color: Theme.grayMid; font.bold: false; font.pixelSize: Theme.small
                }
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: m => {
                    win.select(row.index)
                    if (m.button === Qt.RightButton) ctx.openAt(row, m.x, m.y)
                    else win.paste(row.e, true)
                }
            }
        }
        Txt {
            visible: list.count === 0
            anchors.centerIn: parent
            width: parent.width - 40
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            font.bold: false
            color: Theme.grayMid
            text: !Clipboard.checked ? "" : !Clipboard.available ? Strings.t("clMissing")
                  : !Settings.clipHistory && Clipboard.count === 0 ? Strings.t("clOff")
                  : Clipboard.count === 0 ? Strings.t("clEmpty") : Strings.t("clNone")
        }
    }
    HoverScrollBar { flick: list; anchors.rightMargin: -10 }

    // ── footer: the keys in one line (or the pending confirmation) and the count ──
    Item {
        id: foot
        x: 22; width: parent.width - 44; height: 28
        y: list.y + list.height + 8
        Row {
            visible: win.armed === ""
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - count.width - 14       // never under the count
            clip: true
            spacing: 12
            Repeater {
                model: [["↑↓", "clSelect"], ["↵", Settings.clipPaste ? "clPaste" : "clCopy"], ["tab", "clFilter"],
                        ["^P", win.cur && win.cur.pinned ? "clUnpin" : "clPin"], ["del", "clDelete"], ["esc", "clClose"]]
                Row {
                    required property var modelData
                    spacing: 6
                    Caption { text: modelData[0]; color: Theme.grayLight; font.pixelSize: 10; font.letterSpacing: win.nothing ? 1.6 : 0.4 }
                    Caption { text: Strings.t(modelData[1]); font.pixelSize: 10; font.letterSpacing: win.nothing ? 1.6 : 0.4 }
                }
            }
        }
        Row {
            visible: win.armed !== ""
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            Caption {
                text: win.armed === "clear" ? Strings.t("clClearAsk").replace("%1", win.unpinned) : Strings.t("clPinAsk")
                color: Theme.white; font.pixelSize: 10
            }
            Caption { visible: win.armed === "clear"; text: "↵ " + Strings.t("clConfirm") + "   esc " + Strings.t("clCancel"); font.pixelSize: 10 }
        }
        // count: Doto digits + label (Nothing), a small label otherwise
        Row {
            id: count
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            DotText { visible: win.nothing; text: String(win.view.length); font.pixelSize: 18; color: Theme.grayLight; anchors.verticalCenter: parent.verticalCenter }
            Caption {
                anchors.verticalCenter: parent.verticalCenter
                text: (win.nothing ? "" : win.view.length + " ") + Strings.t(win.view.length === 1 ? "clEntry" : "clEntries")
                font.pixelSize: 10
            }
        }
    }

    // ── right click: the actions of an entry ──
    MouseArea { anchors.fill: parent; visible: ctx.visible; z: 9; onClicked: ctx.visible = false }
    Rectangle {
        id: ctx
        visible: false
        z: 10
        property var entry: null
        property int sel: 0
        readonly property var items: entry ? [
            { t: Settings.clipPaste ? "clPaste" : "clCopy", run: () => win.paste(entry, true) },
            { t: "clCopy", run: () => win.paste(entry, false) },
            { t: entry.pinned ? "clUnpin" : "clPin", run: () => Clipboard.togglePin(entry) },
            { t: "clDelete", run: () => { win.armed = entry.pinned ? "pin:" + entry.pin : ""; win.del(entry) } }
        ] : []
        function openAt(item, mx, my) {
            entry = item.e; sel = 0
            const p = item.mapToItem(ctx.parent, mx, my)
            x = Math.min(p.x, ctx.parent.width - width - 10); y = Math.min(p.y, ctx.parent.height - height - 10)
            visible = true
        }
        function step(n) { sel = (sel + n + items.length) % items.length }
        function run(i) { const it = items[i]; visible = false; if (it) it.run() }
        width: 180; height: col.implicitHeight + 12
        radius: win.nothing ? 16 : Theme.radius
        color: win.nothing ? "#000000" : Theme.panelBg
        border.width: 1; border.color: win.nothing ? Nothing.line : Theme.line
        Column {
            id: col
            x: 6; y: 6; width: parent.width - 12
            Repeater {
                model: ctx.items
                Rectangle {
                    required property var modelData
                    required property int index
                    width: col.width; height: 30
                    radius: win.nothing ? 15 : 4
                    color: index === ctx.sel ? (win.nothing ? "#ffffff" : Theme.selected) : "transparent"
                    Caption {
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        text: Strings.t(modelData.t)
                        color: index === ctx.sel && win.nothing ? "#000000" : Theme.grayLight
                    }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: ctx.sel = index; onClicked: ctx.run(index) }
                }
            }
        }
    }
}
