import QtQuick
import QtQuick.Shapes
import "../../core"
import "../../services"
import "../../components"
import "../../settings"

// Performance tab: CPU / GPU / RAM with their top 3 apps, network, the shell's own usage and storage.
// Totals come from Stats, the rest from Perf; both sample only while this tab exists.
Column {
    id: tab
    spacing: 8
    Component.onCompleted: { Stats.demand++; Perf.demand++; Perf.refreshStorage() }
    Component.onDestruction: { Stats.demand--; Perf.demand-- }
    Timer { interval: 60000; repeat: true; running: true; onTriggered: Perf.refreshStorage() }

    function pct(v) { return v >= 10 ? Math.round(v) + "%" : v.toFixed(1) + "%" }
    function rate(b) { return Perf.bytes(b) + "/s" }

    // history as bars that grow from the bottom (Nothing theme)
    component Spark: Row {
        id: sp
        property var values: []
        property real max: 100
        spacing: 1
        Repeater {
            model: sp.values
            delegate: Rectangle {
                required property var modelData
                anchors.bottom: parent.bottom
                width: Math.max(1, (sp.width - (Perf.historyLength - 1)) / Perf.historyLength)
                height: Math.max(1, sp.height * Math.min(1, modelData / Math.max(1, sp.max)))
                radius: 1
                color: Theme.accent
                opacity: 0.3 + 0.7 * Math.min(1, modelData / Math.max(1, sp.max))
            }
        }
    }
    // top 3 list: name, value and a bar relative to the first
    component Top: Column {
        id: tl
        property var items: []
        property var fmt: v => v
        readonly property real most: items.length ? items[0].v : 0
        spacing: 5
        Repeater {
            model: tl.items
            delegate: Item {
                required property var modelData
                required property int index
                width: tl.width; height: 17
                Txt { width: parent.width - val.width - 6; text: modelData.name; color: index === 0 ? Theme.white : Theme.foreground; font.pixelSize: Theme.small; font.bold: index === 0 }
                Txt { id: val; anchors.right: parent.right; text: tl.fmt(modelData.v); color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
                DotMeter {
                    visible: Theme.nothing
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    dot: 2; gap: 2
                    value: tl.most > 0 ? modelData.v / tl.most : 0
                    litColor: index === 0 ? Theme.white : Theme.grayLight
                }
                Rectangle {
                    visible: !Theme.nothing
                    anchors.bottom: parent.bottom
                    height: 2; radius: 1; color: Qt.alpha(Theme.accent, index === 0 ? 0.9 : 0.5)
                    width: parent.width * (tl.most > 0 ? modelData.v / tl.most : 0)
                    Behavior on width { NumberAnimation { duration: Theme.dur(400); easing.type: Easing.OutCubic } }
                }
            }
        }
        // nothing to list: "…" until the first sample (some app always uses memory), then a sentence
        Txt {
            readonly property bool waiting: Theme.nothing || Perf.topMem.length === 0
            visible: tl.items.length === 0
            text: waiting ? "…" : Labels.pick(["Nenhum app em uso agora", "No app using it now"])
            color: Theme.grayMid; font.pixelSize: waiting ? Theme.fontSize : Theme.small; font.bold: waiting
        }
    }
    // CPU / GPU / RAM card
    component Unit: Card {
        id: u
        property string icon: ""
        property string label: ""
        property real value: 0                  // 0..100
        property int degrees: -1                // °C, -1 = unknown
        readonly property string temp: degrees >= 0 ? degrees + "°C" : ""
        property string note: ""                // in the title's corner when there is no temperature
        property var lines: []                  // detail lines beside the ring
        property var history: []
        property var apps: []
        property var fmt: v => v
        height: 236
        Txt { id: head; x: 12; y: 10; text: u.icon + "  " + u.label; color: Theme.white }
        Txt {
            readonly property bool hot: u.degrees >= 80
            visible: !Theme.nothing
            anchors { right: parent.right; rightMargin: 12; baseline: head.baseline }
            text: u.temp || u.note
            color: hot ? Theme.white : Theme.grayMid; font.pixelSize: Theme.small; font.bold: hot
        }
        Rectangle {
            visible: Theme.nothing && u.temp !== ""
            anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 8 }
            width: tempTxt.implicitWidth + 14; height: 20; radius: 10
            color: Qt.alpha(Theme.accent, 0.15); border.width: 1; border.color: Qt.alpha(Theme.accent, 0.4)
            Txt { id: tempTxt; anchors.centerIn: parent; text: Theme.g(0xf2c9) + " " + u.temp; color: Theme.white; font.pixelSize: Theme.small }
        }
        Ring {
            id: ring
            x: 12; y: 38; width: 76; height: 76; thickness: 7
            value: u.value / 100
            color: u.value >= 85 ? Theme.white : Theme.accent
            Txt { anchors.centerIn: parent; text: Math.round(u.value) + "%"; font.pixelSize: 15; color: Theme.white }
        }
        Column {
            anchors { left: ring.right; leftMargin: 12; right: parent.right; rightMargin: Theme.nothing ? 10 : 12; top: ring.top; topMargin: Theme.nothing ? 2 : 8 }
            spacing: Theme.nothing ? 3 : 6
            Repeater {
                model: u.lines
                delegate: Txt { required property var modelData; width: parent.width; text: modelData; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
            }
            Spark { visible: Theme.nothing; width: parent.width; height: 26; values: Theme.nothing ? u.history : [] }
            // the history as a line over a soft area, drawn again only when a sample arrives. (Not an inline component:
            // Qt does not find one that is new to a file when the shell reloads in the same process.)
            Item {
                id: tr
                readonly property var values: Theme.nothing ? [] : u.history
                visible: !Theme.nothing
                width: parent.width; height: 38
                readonly property real scaleMax: Math.max.apply(null, [25].concat(values))      // a quiet history stays low
                readonly property var points: values.map((v, i) => Qt.point(i * width / (Stats.historyLength - 1), (height - 1) - (height - 2) * Math.max(0, v) / scaleMax))
                readonly property point last: points.length ? points[points.length - 1] : Qt.point(0, 0)
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
                Shape {
                    anchors.fill: parent
                    visible: tr.points.length > 1
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: LinearGradient {
                            x1: 0; y1: 0; x2: 0; y2: tr.height
                            GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.28) }
                            GradientStop { position: 1; color: Qt.alpha(Theme.accent, 0.04) }
                        }
                        PathPolyline { path: tr.points.length > 1 ? [Qt.point(0, tr.height)].concat(tr.points, [Qt.point(tr.last.x, tr.height), Qt.point(0, tr.height)]) : [] }
                    }
                    ShapePath {
                        strokeColor: Theme.accent; strokeWidth: 1.5; fillColor: "transparent"
                        joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap
                        PathPolyline { path: tr.points.length > 1 ? tr.points : [] }
                    }
                }
                // a single sample is a point
                Rectangle { visible: tr.points.length === 1; y: tr.last.y - 2; width: 3; height: 3; radius: 1.5; color: Theme.accent }
            }
        }
        Rectangle { x: 12; y: 124; width: parent.width - 24; height: 1; color: Theme.line }
        Txt { x: 12; y: 132; text: Labels.pick(["Maior uso", "Top apps"]); color: Theme.grayMid; font.pixelSize: 10 }
        Top { x: 12; y: 152; width: parent.width - 24; items: u.apps; fmt: u.fmt }
    }

    // apps whose share would read "0.0%" are left out (Nothing: all three are listed)
    function busy(apps) { return Theme.nothing ? apps : apps.filter(a => pct(a.v) !== "0.0%") }
    readonly property string ramFree: (Number(Stats.ramTotal) - Number(Stats.ramUsed)).toFixed(1) + " GB"

    Row {
        width: parent.width; spacing: 8
        Unit {
            order: 0; width: (parent.width - 16) / 3
            icon: Theme.g(0xf2db); label: "CPU"
            value: Math.max(0, Stats.cpu); degrees: Stats.cpuTemp
            lines: [Labels.pick(["Uso total", "Total load"])]
            history: Stats.cpuHistory
            apps: tab.busy(Perf.topCpu); fmt: v => tab.pct(v)
        }
        Unit {
            order: 1; width: (parent.width - 16) / 3
            icon: Theme.g(0xf08ae); label: "GPU"
            value: Math.max(0, Stats.gpu); degrees: Stats.gpuTemp
            lines: [Stats.gpu < 0 ? Labels.pick(["Em repouso", "Idle"]) : Labels.pick(["Uso total", "Total load"])]
            history: Stats.gpuHistory
            apps: tab.busy(Perf.topGpu); fmt: v => tab.pct(v)
        }
        Unit {
            order: 2; width: (parent.width - 16) / 3
            icon: Theme.g(0xf035b); label: Labels.pick(["Memória", "Memory"])
            value: Stats.ramPct
            note: tab.ramFree + Labels.pick([" livre", " free"])
            lines: [Stats.ramUsed + " / " + Stats.ramTotal + " GB"].concat(Theme.nothing ? [Labels.pick(["Livre ", "Available "]) + tab.ramFree] : [])
            history: Stats.ramHistory
            apps: Perf.topMem; fmt: v => Perf.bytes(v)
        }
    }

    Row {
        width: parent.width; spacing: 8
        // ── network ──
        Card {
            id: net
            order: 3
            width: (parent.width - 8) * 2 / 3; height: 150
            readonly property real highest: Math.max.apply(null, Perf.rxHistory.concat(Perf.txHistory, [0]))
            readonly property real peak: Math.max(1024, highest)      // the graph's scale, never below 1 KB/s
            Txt { id: netHead; x: 12; y: 10; text: Theme.g(0xf0ac) + "  Internet"; color: Theme.white }
            Txt {
                visible: !Theme.nothing
                anchors { right: parent.right; rightMargin: 12; baseline: netHead.baseline }
                text: Labels.pick(["pico ", "peak "]) + tab.rate(net.highest)
                color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false
            }
            Column {
                x: 12; y: 36; width: 150
                spacing: 6
                Column {
                    Txt { text: Theme.g(0xf063) + "  " + tab.rate(Perf.rx); color: Theme.white; font.pixelSize: 16 }
                    Txt { text: Labels.pick(["Download · total ", "Download · total "]) + Perf.bytes(Perf.rxTotal); color: Theme.grayMid; font.pixelSize: 10; font.bold: false }
                }
                Column {
                    Txt { text: Theme.g(0xf062) + "  " + tab.rate(Perf.tx); color: Theme.foreground; font.pixelSize: 16 }
                    Txt { text: Labels.pick(["Upload · total ", "Upload · total "]) + Perf.bytes(Perf.txTotal); color: Theme.grayMid; font.pixelSize: 10; font.bold: false }
                }
            }
            // download grows up from the middle line, upload down from it
            Item {
                id: graph
                anchors { left: parent.left; leftMargin: 176; right: parent.right; rightMargin: 12; top: parent.top; topMargin: Theme.nothing ? 14 : 36; bottom: parent.bottom; bottomMargin: 14 }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 1; color: Theme.line }
                Row {
                    width: parent.width; height: parent.height / 2 - 1
                    spacing: 1
                    Repeater {
                        model: Perf.rxHistory
                        delegate: Rectangle {
                            required property var modelData
                            anchors.bottom: parent.bottom
                            width: Math.max(1, (graph.width - (Perf.historyLength - 1)) / Perf.historyLength)
                            height: Math.max(1, parent.height * modelData / net.peak)
                            radius: 1; color: Theme.accent; opacity: 0.85
                        }
                    }
                }
                Row {
                    y: parent.height / 2 + 1
                    width: parent.width; height: parent.height / 2 - 1
                    spacing: 1
                    Repeater {
                        model: Perf.txHistory
                        delegate: Rectangle {
                            required property var modelData
                            width: Math.max(1, (graph.width - (Perf.historyLength - 1)) / Perf.historyLength)
                            height: Math.max(1, parent.height * modelData / net.peak)
                            radius: 1; color: Theme.grayLight; opacity: 0.55
                        }
                    }
                }
                Txt { visible: Theme.nothing; anchors { right: parent.right; top: parent.top } text: tab.rate(net.peak); color: Theme.grayMid; font.pixelSize: 9; font.bold: false }
            }
        }
        // ── the shell itself ──
        Card {
            order: 4
            width: (parent.width - 8) / 3; height: 150
            Txt { x: 12; y: 10; text: Theme.g(0xf08c7) + "  Monolith Shell"; color: Theme.white }
            Column {
                x: 12; y: 40; width: parent.width - 24
                spacing: 9
                Repeater {
                    model: [
                        { k: "CPU", v: tab.pct(Perf.selfCpu), f: Perf.selfCpu / 10 },
                        { k: "RAM", v: Perf.bytes(Perf.selfMem), f: Perf.selfMem / (1024 * 1024 * 1024) },
                        { k: "GPU", v: tab.pct(Perf.selfGpu), f: Perf.selfGpu / 20 }
                    ]
                    delegate: Column {
                        required property var modelData
                        width: parent.width; spacing: 3
                        Item {
                            width: parent.width; height: 15
                            Txt { text: modelData.k; color: Theme.grayMid; font.pixelSize: Theme.small }
                            Txt { anchors.right: parent.right; text: modelData.v; color: Theme.white; font.pixelSize: Theme.small }
                        }
                        Rectangle {
                            width: parent.width; height: 4; radius: 2; color: Theme.grayDark
                            Rectangle { width: Theme.nothing || modelData.f > 0 ? Math.max(4, parent.width * Math.min(1, modelData.f)) : 0; height: parent.height; radius: 2; color: Theme.accent
                                        Behavior on width { NumberAnimation { duration: Theme.dur(400) } } }
                        }
                    }
                }
            }
        }
    }

    // ── storage: one block per disk, a bar per mounted partition. Fixed columns (mount and file system, bar,
    // used / total, free), so every bar has the same length ──
    Card {
        order: 5
        width: parent.width; height: disks.height + 46
        Txt { x: 12; y: 10; text: Theme.g(0xf0a0) + "  " + Labels.pick(["Armazenamento", "Storage"]); color: Theme.white }
        Column {
            id: disks
            x: 12; y: 36; width: parent.width - 24
            spacing: 10
            Repeater {
                model: Perf.disks
                delegate: Column {
                    required property var modelData
                    width: disks.width; spacing: 5
                    Row {
                        visible: !Theme.nothing
                        spacing: 10
                        Txt { text: modelData.model || modelData.name; color: Theme.foreground; font.pixelSize: Theme.small }
                        Txt { text: (modelData.model ? modelData.name + "  ·  " : "") + Perf.bytes(modelData.size); color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
                    }
                    Txt { visible: Theme.nothing; text: modelData.name + (modelData.model ? "  ·  " + modelData.model : "") + "  ·  " + Perf.bytes(modelData.size); color: Theme.foreground; font.pixelSize: Theme.small }
                    Repeater {
                        model: modelData.parts
                        delegate: Item {
                            id: part
                            required property var modelData
                            readonly property real f: modelData.size > 0 ? modelData.used / modelData.size : 0
                            width: disks.width; height: 18
                            Txt { id: mount; visible: !Theme.nothing; width: Math.min(implicitWidth, 164 - fs.implicitWidth - 8); anchors.verticalCenter: parent.verticalCenter
                                  text: modelData.mount; color: Theme.foreground; font.pixelSize: Theme.small; font.bold: false }
                            Txt { id: fs; visible: !Theme.nothing; x: mount.width + 8; anchors.verticalCenter: parent.verticalCenter
                                  text: modelData.fs; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
                            Txt { visible: Theme.nothing; width: 150; anchors.verticalCenter: parent.verticalCenter; text: modelData.mount + "  " + modelData.fs; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
                            Rectangle {
                                x: Theme.nothing ? 156 : 176; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - x - (Theme.nothing ? info.width + 10 : usedCol.width + freeCol.width + 12); height: 6; radius: 3
                                color: Theme.nothing ? "transparent" : Theme.grayDark
                                DotMeter { visible: Theme.nothing; anchors.fill: parent; dot: 5; value: part.f
                                           litColor: part.f >= 0.9 ? Theme.white : Theme.grayLight }
                                Rectangle {
                                    visible: !Theme.nothing
                                    width: parent.width * part.f; height: parent.height; radius: 3
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.55) }
                                        GradientStop { position: 1; color: part.f >= 0.9 ? Theme.white : Theme.accent }
                                    }
                                }
                            }
                            Txt { id: usedCol; visible: !Theme.nothing; width: 116; anchors { right: freeCol.left; verticalCenter: parent.verticalCenter }
                                  horizontalAlignment: Text.AlignRight; text: Perf.bytes(modelData.used) + " / " + Perf.bytes(modelData.size)
                                  color: Theme.foreground; font.pixelSize: Theme.small; font.bold: false }
                            Txt { id: freeCol; visible: !Theme.nothing; width: 100; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                  horizontalAlignment: Text.AlignRight; text: Perf.bytes(modelData.avail) + Labels.pick([" livre", " free"])
                                  color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
                            Txt {
                                id: info
                                visible: Theme.nothing
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                text: Perf.bytes(modelData.used) + " / " + Perf.bytes(modelData.size) + "  ·  " + Perf.bytes(modelData.avail) + Labels.pick([" livre", " free"])
                                color: Theme.foreground; font.pixelSize: Theme.small; font.bold: false
                            }
                        }
                    }
                }
            }
        }
    }
}
