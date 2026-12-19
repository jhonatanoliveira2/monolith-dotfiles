import QtQuick
import Quickshell
import "core"
import "services"
import "menus"

// Harness for tests/test-shell.sh: the stats menu's per-metric block (StatsMenu.Metric) with fixed samples.
// Logs the chart's scale, its points (right-aligned, no NaN), the header texts and the temperature's levels.
ShellRoot {
    id: root
    function pts(m) { return m.points.map(p => Math.round(p.x * 10) / 10 + ":" + Math.round(p.y * 10) / 10).join(" ") }
    function finite(m) { return m.points.every(p => isFinite(p.x) && isFinite(p.y)) }
    FloatingWindow {
        visible: true
        implicitWidth: 304; implicitHeight: 600
        color: "black"
        Column {
            width: 304
            StatsMenu.Metric { id: idle; first: true; name: "CPU"; icon: Theme.glyph.cpu; pct: 3; temp: 43; samples: [3, 14, 5] }
            StatsMenu.Metric { id: mid; name: "CPU"; pct: 30; temp: 85; samples: [10, 30, 26] }
            StatsMenu.Metric { id: busy; name: "CPU"; pct: 100; temp: 95; samples: [60, 100] }
            StatsMenu.Metric { id: none; name: "GPU"; pct: -1; temp: -1; samples: [] }
            StatsMenu.Metric { id: one; name: "GPU"; pct: 7; temp: 50; samples: [7] }
            StatsMenu { id: menuView }      // the whole menu (MenuWindow stubbed by the test: an Item that loads its content)
            StatsMenu.Metric { id: full; name: "RAM"; last: true; pct: 36; detail: "11.2 / 31.2 G"; samples: Array.from({ length: 45 }, (_, i) => i) }
        }
    }
    Timer {
        interval: 600; running: true
        onTriggered: {
            console.log("RESULT theme=" + (Theme.nothing ? "nothing" : "default"))
            console.log("RESULT top=" + [idle.ceiling, mid.ceiling, busy.ceiling, none.ceiling, one.ceiling, full.ceiling].join("/"))
            console.log("RESULT peak=" + [idle.peakText, none.peakText].join("|"))
            console.log("RESULT count=" + [idle.points.length, none.points.length, one.points.length, full.points.length].join("/"))
            console.log("RESULT finite=" + [idle, mid, busy, none, one, full].every(root.finite))
            // right-aligned: the newest sample at the same x whatever the count, one history step apart
            const step = full.points[1].x - full.points[0].x
            console.log("RESULT right=" + (Math.abs(idle.points[2].x - full.points[39].x) < 0.01 && Math.abs(one.points[0].x - full.points[39].x) < 0.01
                                           && Math.abs(idle.points[2].x - idle.points[1].x - step) < 0.01))
            console.log("RESULT full=" + (full.points[0].x === 0) + "/" + full.peakText)
            console.log("RESULT y=" + Math.round(idle.points[1].y * 10) / 10 + "/" + Math.round(busy.points[1].y * 10) / 10 + "/" + idle.plotHeight)
            console.log("RESULT pct=" + [idle.pctText, none.pctText].join("|"))
            console.log("RESULT width=" + (idle.pctWidth === busy.pctWidth && idle.pctWidth === none.pctWidth && idle.pctWidth > 0))
            console.log("RESULT detail=" + [idle.detailText, none.detailText, full.detailText].join("|"))
            console.log("RESULT graph=" + [none.chartVisible, one.chartVisible, one.dotVisible, none.dotVisible].join("/"))
            const lvl = m => (Qt.colorEqual(m.detailColor, Theme.grayMid) ? "mid" : Qt.colorEqual(m.detailColor, Theme.white) ? "white" : Qt.colorEqual(m.detailColor, Theme.alert) ? "alert" : "?") + (m.chip ? "+chip" : "")
            console.log("RESULT temp=" + [idle, mid, busy].map(lvl).join("/"))
            console.log("RESULT bold=" + busy.detailBold)
            // the menu's three blocks against Stats (read right after each change: bindings update synchronously)
            const b = menuView.content.children
            Stats.cpu = -1; Stats.gpu = -1; Stats.gpuTemp = -1; Stats.ramUsed = "1.5"; Stats.ramTotal = "8.0"; Stats.ramPct = 19
            const w1 = [b[0].pctText, b[1].visible, b[2].detailText, b[2].pctText].join("/")
            Stats.gpuTemp = 70
            const w2 = [b[1].visible, b[1].graph, b[1].detailText].join("/")
            Stats.gpu = 12
            const w3 = [b[1].graph, b[1].pctText].join("/")
            console.log("RESULT wiring=" + w1 + "|" + w2 + "|" + w3)
            Qt.quit()
        }
    }
}
