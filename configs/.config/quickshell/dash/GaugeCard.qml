import QtQuick
import "../core"
import "../services"
import "../components"
import "dash.js" as Dash

// Circular gauge of the processor doing the work: the GPU while it reports a load, else the CPU (Stats keeps a
// dedicated GPU that sleeps asleep: it is never read then, see scripts/sysmon-stream.sh). LEDs around the
// circle in the Nothing theme (Ring -> LedRing), a continuous arc otherwise.
DashCard {
    id: card
    round: true
    Component.onCompleted: Stats.demand++
    Component.onDestruction: Stats.demand--
    readonly property var g: Dash.gauge({ cpu: Stats.cpu, cpuTemp: Stats.cpuTemp, gpu: Stats.gpu, gpuTemp: Stats.gpuTemp })

    LedRing {          // finer than Ring's own LED ring: a dot every 7.5 degrees
        visible: Theme.nothing
        anchors.centerIn: parent
        width: card.width - 26; height: width
        count: 48; dot: Math.max(3, Math.round(width / 40))
        value: card.g.value / 100
        offColor: Palettes.alpha("#ffffff", 0.14)
    }
    Ring {
        visible: !Theme.nothing
        anchors.centerIn: parent
        width: card.width - 36; height: width
        value: card.g.value / 100
        thickness: 5
    }
    Column {
        anchors.centerIn: parent
        spacing: 4
        DotText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: card.g.known ? card.g.value : "—"
            font.pixelSize: Math.round(card.width * 0.21)
        }
        Caption {
            anchors.horizontalCenter: parent.horizontalCenter
            text: card.g.label + (card.g.temp >= 0 ? " · " + card.g.temp + "°" : "")
        }
    }
}
