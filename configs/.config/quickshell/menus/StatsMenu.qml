import QtQuick
import QtQuick.Shapes
import "../core"
import "../services"
import "../components"

// Details behind the bar's CPU / GPU / RAM readout: one block per metric (header, chart of the last
// samples, footer), separated by a 1 px line.
MenuWindow {
    menu: "stats"
    panelWidth: 320

    // One metric. Top level so tests can build it as StatsMenu.Metric.
    component Metric: Item {
        id: m
        property string icon: ""
        property string name: ""
        property int pct: -1                 // -1: unavailable
        property int temp: -1                // °C, -1: unavailable
        property string detail: ""           // replaces the temperature (RAM: used / total)
        property var samples: []
        property bool graph: true            // false: header only (GPU with a temperature but no load)
        property bool first: false
        property bool last: false

        // samples on screen: the newest, at most one history's worth
        readonly property var shown: {
            const s = samples || []
            return s.length > Stats.historyLength ? s.slice(s.length - Stats.historyLength) : s
        }
        readonly property int peak: shown.length ? Math.max.apply(null, shown) : -1
        // chart top: the smallest of 25 / 50 / 100 that holds the peak
        readonly property int ceiling: peak <= 25 ? 25 : peak <= 50 ? 50 : 100
        readonly property int plotHeight: 34
        readonly property real plotWidth: Math.max(0, width - 20)
        readonly property real inset: 3      // room for the dot and the stroke at the edges
        // one point per sample, a fixed step apart, the newest at the right edge (never stretched)
        readonly property var points: {
            const n = shown.length, end = Math.max(0, plotWidth - inset)
            const step = Stats.historyLength > 1 ? end / (Stats.historyLength - 1) : 0
            const h = plotHeight - 2 * inset, out = []
            for (let i = 0; i < n; i++) {
                const v = Math.max(0, Math.min(ceiling, Number(shown[i]) || 0))
                out.push(Qt.point(end - (n - 1 - i) * step, inset + (1 - v / ceiling) * h))
            }
            return out
        }
        readonly property real crest: points.reduce((y, p) => Math.min(y, p.y), plotHeight)   // highest point
        readonly property bool chartVisible: graph && points.length > 1
        readonly property bool dotVisible: graph && points.length > 0

        readonly property string pctText: pct >= 0 ? String(pct) : "-"
        readonly property string peakText: (Config.language === "en" ? "peak " : "pico ") + (peak >= 0 ? peak + "%" : "-")
        readonly property string detailText: detail !== "" ? detail : temp >= 0 ? temp + "°C" : ""
        // temperature: grey, white from 80 °C; from 90 °C the alert colour (Nothing) or white on a critical plate
        readonly property bool hot: detail === "" && temp >= 90
        readonly property bool chip: hot && !Theme.nothing
        readonly property color detailColor: hot && Theme.nothing ? Theme.alert : detail === "" && temp >= 80 ? Theme.white : Theme.grayMid
        readonly property bool detailBold: chip
        readonly property int chipPad: 5     // the critical plate around the temperature
        readonly property real pctWidth: Math.ceil(numMetrics.advanceWidth + 1 + unitMetrics.advanceWidth)

        width: parent ? parent.width : 0
        height: body.y + body.implicitHeight

        Rectangle { visible: !m.first; width: parent.width; height: 1; color: Theme.line }

        Column {
            id: body
            x: 10; y: m.first ? 0 : 1
            width: m.plotWidth
            topPadding: m.first ? 4 : 12
            bottomPadding: m.last ? 4 : 12
            spacing: 8

            Item {
                width: parent.width; height: 28
                Txt { id: ic; anchors { left: parent.left; verticalCenter: parent.verticalCenter } text: m.icon; font.pixelSize: 15; font.bold: false; color: Theme.grayMid }
                Txt { anchors { left: ic.right; leftMargin: 8; right: det.left; rightMargin: 8; verticalCenter: parent.verticalCenter } text: m.name; color: Theme.grayLight; font.weight: Font.Medium }
                // percentage: number right-aligned against a smaller %, in a fixed width so nothing moves
                Txt { id: unit; visible: m.pct >= 0; anchors { right: parent.right; baseline: num.baseline } text: "%"; font.pixelSize: Theme.small; font.weight: Font.Normal; color: Theme.grayMid }
                Txt { id: num; anchors { right: unit.visible ? unit.left : parent.right; rightMargin: unit.visible ? 1 : 0; verticalCenter: parent.verticalCenter } text: m.pctText; font.family: Theme.fontDot; font.pixelSize: 22; font.weight: Font.DemiBold; color: Theme.white }
                TextMetrics { id: numMetrics; font: num.font; text: "100" }
                TextMetrics { id: unitMetrics; font: unit.font; text: "%" }
                Rectangle { visible: m.chip; anchors { fill: det; leftMargin: -m.chipPad; rightMargin: -m.chipPad; topMargin: -1; bottomMargin: -1 } radius: 4; color: Theme.critical }
                Txt { id: det; anchors { right: parent.right; rightMargin: m.pctWidth + 12 + (m.chip ? m.chipPad : 0); verticalCenter: parent.verticalCenter } text: m.detailText; color: m.detailColor; font.weight: m.detailBold ? Font.Bold : Font.Normal }
            }

            // chart: line, a faint area under it and a dot on the newest sample; redrawn as samples arrive, not animated
            Item {
                visible: m.graph
                width: parent.width; height: m.plotHeight
                Shape {
                    anchors.fill: parent
                    visible: m.chartVisible
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        // the area fades from the curve's crest to the bottom, so a steady high value is no block
                        strokeColor: "transparent"
                        fillGradient: LinearGradient {
                            y1: m.crest; y2: m.plotHeight
                            GradientStop { position: 0; color: Qt.alpha(Theme.white, 0.1) }
                            GradientStop { position: 1; color: Qt.alpha(Theme.white, 0) }
                        }
                        PathPolyline { path: m.chartVisible ? [Qt.point(m.points[0].x, m.plotHeight)].concat(m.points, [Qt.point(m.points[m.points.length - 1].x, m.plotHeight)]) : [] }
                    }
                    ShapePath {
                        strokeColor: Theme.white; strokeWidth: 1.5; fillColor: "transparent"
                        joinStyle: ShapePath.RoundJoin; capStyle: ShapePath.RoundCap
                        PathPolyline { path: m.chartVisible ? m.points : [] }
                    }
                }
                Rectangle {
                    visible: m.dotVisible
                    readonly property point at: m.points.length ? m.points[m.points.length - 1] : Qt.point(0, 0)
                    x: at.x - width / 2; y: at.y - height / 2
                    width: 5; height: 5; radius: 2.5
                    color: Theme.white
                }
            }

            Item {
                visible: m.graph
                width: parent.width; height: 14
                Txt { anchors { left: parent.left; verticalCenter: parent.verticalCenter } text: Math.round(Stats.historyLength * Stats.interval / 60) + " min"; font.pixelSize: Theme.small; font.weight: Font.Normal; color: Theme.grayMid }
                Txt { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: m.peakText; font.pixelSize: Theme.small; font.weight: Font.Normal; color: Theme.grayMid }
            }
        }
    }

    Column {
        width: parent.width

        Metric { first: true; icon: Theme.glyph.cpu; name: "CPU"; pct: Stats.cpu; temp: Stats.cpuTemp; samples: Stats.cpuHistory }
        Metric {
            visible: Stats.gpu >= 0 || Stats.gpuTemp >= 0
            icon: Theme.glyph.gpu; name: "GPU"; pct: Stats.gpu; temp: Stats.gpuTemp; samples: Stats.gpuHistory
            graph: Stats.gpu >= 0
        }
        Metric { last: true; icon: Theme.glyph.ram; name: "RAM"; pct: Stats.ramPct; detail: Stats.ramUsed + " / " + Stats.ramTotal + " G"; samples: Stats.ramHistory }
    }
}
