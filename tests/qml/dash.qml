import QtQuick
import Quickshell
import "core"
import "services"
import "dash/dash.js" as Dash

// Harness for tests/test-shell.sh: the pure helpers of the dashboard cards (dash/dash.js), and the weather disk
// cache (services/Weather.qml reads ~/.cache/monolith/weather.txt at start, without asking the network).
// Prints "RESULT key=value" lines and quits.
ShellRoot {
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    Component.onCompleted: {
        Weather.ok                  // instantiate the singleton now: it reads its cache when the settings are in
        r("greet7en", Dash.greeting(7, "en")); r("greet13pt", Dash.greeting(13, "pt")); r("greet23en", Dash.greeting(23, "en"))
        r("greet4pt", Dash.greeting(4, "pt")); r("greet12en", Dash.greeting(12, "en")); r("greet18pt", Dash.greeting(18, "pt"))
        r("week20201024", Dash.isoWeek(new Date(2020, 9, 24))); r("week20210103", Dash.isoWeek(new Date(2021, 0, 3)))
        r("week20261231", Dash.isoWeek(new Date(2026, 11, 31))); r("week20261208", Dash.isoWeek(new Date(2026, 11, 8)))
        r("dateEn", Dash.dateLine(new Date(2020, 9, 24), "en")); r("datePt", Dash.dateLine(new Date(2020, 9, 24), "pt"))
        r("lettersEn", Dash.weekLetters("en").join("")); r("lettersPt", Dash.weekLetters("pt").join(""))
        r("idxSat", Dash.weekIndex(new Date(2020, 9, 24))); r("idxSun", Dash.weekIndex(new Date(2020, 9, 25))); r("idxMon", Dash.weekIndex(new Date(2020, 9, 26)))
        r("notif0", Dash.notifText(0, "en")); r("notif1", Dash.notifText(1, "pt")); r("notif3", Dash.notifText(3, "en"))
        const g1 = Dash.gauge({ cpu: 6, cpuTemp: 50, gpu: 42, gpuTemp: 40 }), g2 = Dash.gauge({ cpu: 6, cpuTemp: 50, gpu: -1, gpuTemp: -1 })
        const g3 = Dash.gauge({ cpu: -1, cpuTemp: -1, gpu: -1, gpuTemp: -1 })
        r("gaugeGpu", g1.label + ":" + g1.value + ":" + g1.temp); r("gaugeCpu", g2.label + ":" + g2.value + ":" + g2.temp); r("gaugeNone", g3.known)
        r("decPt", Dash.decimal("15.1", "pt")); r("decEn", Dash.decimal("15.1", "en")); r("dash", Dash.orDash(-1, "%")); r("dash54", Dash.orDash(54, "%"))
        r("freshYes", Dash.fresh(1000, 2000, 5000)); r("freshOld", Dash.fresh(1000, 9000, 5000)); r("freshNone", Dash.fresh(0, 2000, 5000))
    }
    Timer {
        interval: 2500; running: true
        onTriggered: {
            if (Quickshell.env("MONOLITH_TEST_SAVE") === "1") Weather.saveCache("Here\t1\t2\n{}\n{}", 123)
            r("weatherOk", Weather.ok); r("weatherTemp", Weather.temp); r("weatherAt", Weather.fetchedAt); r("weatherPlace", Weather.place); quitSoon.start() }
    }
    Timer { id: quitSoon; interval: 400; onTriggered: Qt.quit() }
}
