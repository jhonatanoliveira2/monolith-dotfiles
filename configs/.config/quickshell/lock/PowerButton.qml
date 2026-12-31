import QtQuick
import "../core"
import "../dash"

// One session action of the lock screen: an icon and a small label. With `confirm`, the first click only arms
// it (a "?" and "click again" for 2.5 s) and the second one runs it, as in menus/SessionMenu.qml.
Item {
    id: b
    property string icon: ""
    property string label: ""
    property bool confirm: false
    property bool armed: false
    signal activated()
    readonly property bool en: Settings.language === "en"
    width: 76; height: 66

    Rectangle {
        id: disc
        anchors.horizontalCenter: parent.horizontalCenter
        width: 40; height: 40; radius: 20
        color: b.armed ? Theme.selected : ma.containsMouse ? Theme.hover : Theme.nothing ? Palettes.alpha("#0d0d0d", 0.8) : "transparent"
        border.width: 1
        border.color: b.armed ? Theme.white : ma.containsMouse ? Theme.grayMid : (Theme.nothing ? Palettes.alpha("#ffffff", 0.10) : Theme.line)
        Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }
        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: b.armed ? "?" : b.icon
            color: b.armed || ma.containsMouse ? Theme.white : Theme.grayLight
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16; font.bold: b.armed
        }
    }
    Caption {
        anchors { horizontalCenter: parent.horizontalCenter; top: disc.bottom; topMargin: 8 }
        text: b.armed ? (b.en ? "Again" : "De novo") : b.label
        color: b.armed ? Theme.white : Theme.nothing ? Theme.grayLight : Theme.grayMid        // Nothing: drawn on the wallpaper
        font.pixelSize: 9
        font.letterSpacing: Theme.nothing ? 1.4 : 0.2
    }
    Timer { id: disarm; interval: 2500; onTriggered: b.armed = false }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (b.confirm && !b.armed) { b.armed = true; disarm.restart(); return }
            b.armed = false
            b.activated()
        }
    }
}
