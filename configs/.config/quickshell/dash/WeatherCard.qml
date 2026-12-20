import QtQuick
import "../core"
import "../services"
import "../components"
import "dash.js" as Dash

// Weather now: icon, temperature, condition and the day's min / max (services/Weather.qml). It never asks the
// network itself: the lock screen shows the cached answer (Weather's disk cache) while it is younger than
// `maxAge`, else a dash and "no data".
DashCard {
    id: card
    round: true
    property double maxAge: 6 * 3600 * 1000
    property double now: Date.now()
    readonly property bool has: Weather.ok && Dash.fresh(Weather.fetchedAt, now, maxAge)
    readonly property bool en: Settings.language === "en"
    Timer { interval: 60000; repeat: true; running: card.visible; onTriggered: card.now = Date.now() }

    Column {
        anchors.centerIn: parent
        spacing: 6
        Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            text: card.has ? Weather.glyph : Theme.g(0xf0590)
            color: card.has ? Theme.white : Theme.grayDark
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Math.round(card.width * 0.17)
        }
        DotText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: card.has ? Weather.temp + "°" : "—"
            font.pixelSize: Math.round(card.width * 0.21)
        }
        Caption {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, card.width * 0.7)
            horizontalAlignment: Text.AlignHCenter
            text: card.has ? Weather.desc : (card.en ? "No data" : "Sem dados")
        }
        Caption {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: card.has
            text: Weather.tmin + "° / " + Weather.tmax + "°"
        }
    }
}
