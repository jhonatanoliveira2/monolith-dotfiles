import QtQuick
import "../core"
import "../services"
import "../components"
import "model.js" as Model

// One placed widget: the card (shape, style, radius and opacity of the instance, the theme's when not set), the
// widget's own file (Widgets.types[].file, given `k`, `layout` and `options`) and, in edit mode, the drag handling
// (snapped to Widgets.grid), the corner resize handle, the size presets, a remove button and its name.
Item {
    id: host
    property var entry: null
    property bool editing: false
    readonly property var type: entry ? Widgets.type(entry.type) : null
    // while the corner handle is dragged: the size shown before it is saved
    property var live: null
    readonly property var dims: !entry ? ({ w: 0, h: 0, k: 1, layout: "normal" })
                                : live ? Widgets.dims(Object.assign({}, entry, live)) : Widgets.dims(entry)
    readonly property int size: Widgets.sizeOf(entry)
    readonly property var shape: entry ? Object.assign({}, entry, { w: dims.w, h: dims.h }) : ({ w: 0, h: 0 })
    readonly property string style: entry && entry.style ? entry.style : "glass"
    readonly property real fill: entry && typeof entry.opacity === "number" ? entry.opacity
                                 : style === "card" ? 1 : Config.widgetOpacity
    readonly property bool locked: !!(entry && entry.locked)

    x: entry ? entry.x : 0
    y: entry ? entry.y : 0
    z: entry && entry.z ? entry.z : 0
    width: dims.w
    height: dims.h
    Behavior on width { NumberAnimation { duration: Theme.dur(220); easing.type: Easing.OutCubic } }
    Behavior on height { NumberAnimation { duration: Theme.dur(220); easing.type: Easing.OutCubic } }

    // appear
    opacity: 0; scale: 0.94
    Component.onCompleted: { opacity = 1; scale = 1 }
    Behavior on opacity { NumberAnimation { duration: Theme.dur(240) } }
    Behavior on scale { NumberAnimation { duration: Theme.dur(260); easing.type: Easing.OutBack } }

    // the card. glass: the panel colour at the theme's widget opacity (the look widgets always had); card: solid;
    // outline: only the border; none: nothing (a border only while editing)
    Rectangle {
        id: card
        anchors.fill: parent
        radius: Model.radius(host.shape, Theme.menuRadius)
        color: host.style === "glass" || host.style === "card" ? Palettes.alpha(Theme.p.panel, host.fill) : "transparent"
        border.width: host.style === "none" && !host.editing ? 0 : 1
        border.color: dragArea.drag.active || resizer.pressed ? Theme.accent : host.editing ? Theme.grayMid
                      : host.style === "outline" ? Theme.grayMid : Theme.line
        Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }
        DotGrid {
            visible: host.style === "glass" || host.style === "card"
            anchors.fill: parent; anchors.margins: Math.max(parent.radius / 2, host.entry && host.entry.shape === "circle" ? parent.width * 0.15 : 0)
            strength: 0.06
        }
    }
    Loader {
        id: content
        readonly property var pad: Model.padding(host.shape, host.dims.k)
        anchors { fill: parent; leftMargin: pad.x; rightMargin: pad.x; topMargin: pad.y; bottomMargin: pad.y }
        source: host.type ? Qt.resolvedUrl(host.type.file) : ""
        onLoaded: {
            if (item.k !== undefined) item.k = Qt.binding(() => host.dims.k)
            if (item.layout !== undefined) item.layout = Qt.binding(() => host.dims.layout)
            if (item.options !== undefined) item.options = Qt.binding(() => host.entry && host.entry.options ? host.entry.options : ({}))
        }
        onStatusChanged: if (status === Loader.Error) console.warn("[widgets] cannot load", host.type ? host.type.file : "?")
    }

    // ── edit mode ──
    MouseArea {
        id: dragArea
        anchors.fill: parent
        enabled: host.editing && !host.locked
        visible: host.editing
        cursorShape: dragArea.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        drag.target: host
        drag.minimumX: 0; drag.minimumY: 0
        drag.maximumX: host.parent ? host.parent.width - host.width : 0
        drag.maximumY: host.parent ? host.parent.height - host.height : 0
        onReleased: if (host.entry) Widgets.move(host.entry.uid, host.x, host.y)
    }
    Rectangle {
        visible: host.editing
        anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
        width: tag.implicitWidth + 12; height: 20; radius: 4
        color: Theme.tint(0.12)
        Txt { id: tag; anchors.centerIn: parent; text: Widgets.name(host.type) + (host.entry && host.entry.temp ? (Settings.language === "en" ? " · temporary" : " · temporário") : ""); font.pixelSize: 10; color: Theme.foreground }
    }
    // size: small / medium / large
    Row {
        visible: host.editing
        anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
        spacing: 2
        Repeater {
            model: 3
            delegate: Rectangle {
                required property int index
                readonly property bool on: host.size === index
                width: 22; height: 20; radius: 4
                color: on ? Theme.accent : sz.containsMouse ? Theme.hover : Theme.tint(0.12)
                Txt { anchors.centerIn: parent; text: Widgets.sizeName(parent.index); font.pixelSize: 10; color: parent.on ? Theme.onAccent : Theme.foreground }
                MouseArea { id: sz; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (host.entry) Widgets.resize(host.entry.uid, parent.index) }
            }
        }
    }
    Rectangle {
        visible: host.editing
        anchors { right: parent.right; top: parent.top; margins: -8 }
        width: 24; height: 24; radius: 12
        color: rm.containsMouse ? Theme.white : Theme.panelBg
        border.width: 1; border.color: Theme.grayMid
        Txt { anchors.centerIn: parent; text: Theme.glyph.close; font.pixelSize: 11; color: rm.containsMouse ? Theme.onForeground : Theme.foreground }
        MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (host.entry) Widgets.remove(host.entry.uid) }
    }
    // resize from the bottom-right corner: free, within the type's limits and the shape, snapped to the grid;
    // with Shift the type's preferred proportion is kept
    Rectangle {
        visible: host.editing && !host.locked
        anchors { right: parent.right; bottom: parent.bottom; margins: -6 }
        width: 14; height: 14; radius: 3
        color: resizer.pressed || resizer.containsMouse ? Theme.accent : Theme.panelBg
        border.width: 1; border.color: Theme.grayMid
        MouseArea {
            id: resizer
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.SizeFDiagCursor
            property point start
            property var from: null
            onPressed: m => { start = mapToItem(null, m.x, m.y); from = { w: host.dims.w, h: host.dims.h } }
            onPositionChanged: m => {
                if (!pressed || !host.entry || !host.type) return
                const p = mapToItem(null, m.x, m.y)
                let w = Model.snap(from.w + p.x - start.x), h = Model.snap(from.h + p.y - start.y)
                if ((m.modifiers & Qt.ShiftModifier) && host.type.ratio > 0) { const r = Model.keepRatio(w, h, host.type.ratio); w = r.w; h = r.h }
                const par = host.parent
                if (par) { w = Math.min(w, par.width - host.x); h = Math.min(h, par.height - host.y) }
                host.live = Model.fit(host.type, host.entry.shape, w, h)
            }
            onReleased: {
                if (host.entry && host.live) Widgets.setSize(host.entry.uid, host.live.w, host.live.h)
                host.live = null
            }
        }
    }
}
