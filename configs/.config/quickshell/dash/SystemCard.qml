import QtQuick
import Quickshell.Io
import "../core"
import "../services"
import "../components"
import "dash.js" as Dash

// CPU %, memory in use, GPU temperature and disk use of / in a 2 x 2 grid, and the CPU load of the last minute
// (Stats samples every 3 s: 20 bars). The disk is read with df once a minute while the card is visible.
DashCard {
    id: card
    Component.onCompleted: Stats.demand++
    Component.onDestruction: Stats.demand--
    readonly property string lang: Settings.language
    property int disk: -1
    Process {
        id: df
        command: ["df", "-P", "/"]
        stdout: StdioCollector {
            onStreamFinished: { const m = /\s(\d+)%\s+\/\s*$/m.exec(text); card.disk = m ? Number(m[1]) : -1 }
        }
    }
    Timer { interval: 60000; repeat: true; triggeredOnStart: true; running: card.visible; onTriggered: if (!df.running) df.running = true }

    component Reading: Column {
        property string label: ""
        property string value: ""
        spacing: 6
        Caption { text: parent.label }
        DotText { text: parent.value; font.pixelSize: 34 }
    }
    Grid {
        id: grid
        x: card.pad + 8; anchors.verticalCenter: parent.verticalCenter
        columns: 2; columnSpacing: 56; rowSpacing: 22
        Reading { width: 104; label: "CPU"; value: Dash.orDash(Stats.cpu, "%") }
        Reading { label: "MEM"; value: Dash.decimal(Stats.ramUsed, card.lang) + "G" }
        Reading { label: "GPU"; value: Dash.orDash(Stats.gpuTemp, "°") }
        Reading { label: card.lang === "en" ? "DISK" : "DISCO"; value: Dash.orDash(card.disk, "%") }
    }
    Item {
        anchors { left: grid.right; leftMargin: 48; right: parent.right; rightMargin: card.pad + 8; top: parent.top; bottom: parent.bottom; topMargin: card.pad + 8; bottomMargin: card.pad + 8 }
        Caption { id: cap; text: "CPU · 60 S" }
        History {
            anchors { left: parent.left; right: parent.right; top: cap.bottom; topMargin: 14; bottom: parent.bottom }
            values: Stats.cpuHistory
            slots: 20
        }
    }
}
