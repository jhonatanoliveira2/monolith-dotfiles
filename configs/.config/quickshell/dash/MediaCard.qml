import QtQuick
import "../core"
import "../services"
import "../components"

// Now playing (services/Media.qml, MPRIS): cover, player, title, artist, progress and previous / play-pause /
// next. `active` is false while no player has a track: the parent hides the card then. Red is only the
// play / pause button of the Nothing theme (the theme's accent for it).
DashCard {
    id: card
    readonly property bool active: Media.player !== null && Media.title !== ""
    readonly property bool en: Settings.language === "en"
    Component.onCompleted: Media.consumers++
    Component.onDestruction: Media.consumers--

    DotCover {
        id: cover
        x: card.pad; anchors.verticalCenter: parent.verticalCenter
        width: card.height - 2 * card.pad - 4; height: width; size: width
        source: Media.art
    }
    Column {
        anchors { left: cover.right; leftMargin: card.pad; right: parent.right; rightMargin: card.pad; verticalCenter: parent.verticalCenter }
        spacing: 8
        Caption {
            width: parent.width
            text: (card.en ? "Now playing" : "Tocando") + (Media.player && Media.player.identity ? " · " + Media.player.identity : "")
        }
        Text {
            textFormat: Text.PlainText
            width: parent.width
            text: Media.title
            color: Theme.white
            font.family: Theme.fontSans; font.pixelSize: 24; font.weight: Font.Medium
            elide: Text.ElideRight
        }
        Text {
            textFormat: Text.PlainText
            width: parent.width
            visible: text !== ""
            text: Media.artist
            color: Theme.grayMid
            font.family: Theme.fontSans; font.pixelSize: 15
            elide: Text.ElideRight
        }
        Item { width: 1; height: 4 }
        Meter { width: parent.width; value: Media.progress; dot: 4 }
        Item { width: 1; height: 4 }
        Row {
            spacing: 18
            component Ctl: Text {
                textFormat: Text.PlainText
                id: ctl
                signal activated()
                color: hov.containsMouse ? Theme.white : Theme.grayLight
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                anchors.verticalCenter: parent.verticalCenter
                MouseArea { id: hov; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ctl.activated() }
            }
            Ctl { text: Theme.glyph.prev; onActivated: Media.previous() }
            Rectangle {
                width: 46; height: 46; radius: 23
                color: Theme.nothing ? Nothing.alert : Theme.accent
                opacity: pp.pressed ? 0.7 : 1
                Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: Media.playing ? 0 : 2
                    text: Media.playing ? Theme.glyph.pause : Theme.glyph.play
                    color: Theme.nothing ? "#ffffff" : Theme.onAccent
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                }
                MouseArea { id: pp; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.toggle() }
            }
            Ctl { text: Theme.glyph.next; onActivated: Media.next() }
        }
    }
}
