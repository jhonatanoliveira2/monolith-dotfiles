import QtQuick
import "../core"
import "../components"
import "dash.js" as Dash

// Today: the month, the day in large numbers and the week (Monday first) with today marked.
DashCard {
    id: card
    property date day: new Date()
    readonly property string lang: Settings.language
    // the next midnight (plus a second), so the card turns the page by itself
    Timer {
        running: card.visible; repeat: true
        interval: { const n = new Date(); return Math.max(1000, new Date(n.getFullYear(), n.getMonth(), n.getDate() + 1).getTime() - n.getTime() + 1000) }
        onTriggered: card.day = new Date()
    }

    Caption {
        x: card.pad; y: card.pad
        text: Dash.monthName(card.day.getMonth(), card.lang)
        font.capitalization: Theme.nothing ? Font.AllUppercase : Font.Capitalize
    }
    DotText {
        x: card.pad - 2
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -6
        text: card.day.getDate()
        font.pixelSize: Math.round(card.height * 0.34)
    }
    Row {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: card.pad }
        Repeater {
            model: Dash.weekLetters(card.lang)
            delegate: Item {
                required property string modelData
                required property int index
                readonly property bool today: index === Dash.weekIndex(card.day)
                width: parent.width / 7; height: 18
                Caption {
                    anchors.centerIn: parent
                    text: modelData
                    font.letterSpacing: 0
                    color: parent.today ? Theme.white : Theme.grayMid
                    font.bold: parent.today
                }
                Rectangle {
                    visible: parent.today
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                    width: 8; height: Theme.nothing ? 1.5 : 2
                    color: Theme.nothing ? Theme.white : Theme.accent
                }
            }
        }
    }
}
