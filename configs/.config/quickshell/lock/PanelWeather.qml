import QtQuick
import "../core"
import "../services"
import "../dash/dash.js" as Dash
import "panel.js" as P

// The weather card of the panel lock screen, from the shell's cached answer (the lock asks the network for nothing).
Rectangle {
    id: card
    required property date now
    property bool en: false
    property color tone: Theme.foreground
    readonly property bool has: Weather.ok && Dash.fresh(Weather.fetchedAt, now.getTime(), 6 * 3600 * 1000)
    radius: 14
    color: Palettes.alpha(Theme.p.bar, 0.24)
    border.width: 1; border.color: Theme.tint(0.05)
    // solid sun, moon and clouds, as the other icons of this screen; the rest is the shell's
    function glyph(code, day) { return code <= 1 ? Theme.g(day ? 0xf05a8 : 0xf0f65) : code <= 3 ? Theme.g(0xf015f) : Weather.glyphOf(code, day) }

    component Label: Text {
        textFormat: Text.PlainText
        font.family: Theme.font; font.pixelSize: 11
        color: Theme.grayLight
    }
    Text {
        x: 15; y: 38 - height / 2
        textFormat: Text.PlainText; text: card.has ? card.glyph(Weather.code, Weather.isDay) : Theme.g(0xf0164); color: card.tone
        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 56
    }
    Column {
        anchors { right: parent.right; rightMargin: 15 }
        y: 10
        Label {
            anchors.right: parent.right
            width: Math.min(implicitWidth, card.width - 110); elide: Text.ElideRight
            text: card.has ? Weather.place : (card.en ? "Weather" : "Clima"); color: Theme.foreground
            font.pixelSize: 14; font.weight: Font.Bold
        }
        Label { anchors.right: parent.right; text: card.has ? Weather.desc : (card.en ? "No recent data" : "Sem dados recentes"); font.pixelSize: 12; color: Theme.grayLight }
    }
    Text {
        visible: card.has
        x: 15; y: 132 - height / 2
        textFormat: Text.PlainText; text: Weather.temp + "°"; color: Theme.white
        font.family: Theme.font; font.pixelSize: 32; font.weight: Font.Bold
    }
    Label { visible: card.has; x: 15; y: 163 - height / 2; text: (card.en ? "Feels like " : "Sensação ") + Weather.feels + "°" }
    Row {
        visible: card.has
        anchors { right: parent.right; rightMargin: 14 }
        y: 114
        spacing: 6
        Repeater {
            model: card.has ? P.nextHours(Weather.hourly, Weather.fetchedAt, card.now.getTime(), 4) : []
            delegate: Item {
                id: hour
                required property var modelData
                width: 34; height: 58
                Label { anchors.horizontalCenter: parent.horizontalCenter; y: 0; text: hour.modelData.temp + "°" }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 28 - height / 2
                    textFormat: Text.PlainText; text: card.glyph(hour.modelData.code, hour.modelData.day); color: card.tone
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24
                }
                Label { anchors.horizontalCenter: parent.horizontalCenter; y: 42; text: P.hourLabel(hour.modelData.hour, Settings.clock24 !== false); font.pixelSize: 11 }
            }
        }
    }
}
