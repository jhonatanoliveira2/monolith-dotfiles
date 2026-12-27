import QtQuick
import Quickshell.Widgets
import "../core"
import "../services"
import "../components"
import "panel.js" as P

// The media card of the panel lock screen: round cover, title, artist, time, three buttons, and the sound's
// spectrum along the bottom edge (components/Spectrum.qml reads it, only while something plays).
Rectangle {
    id: card
    property bool en: false
    property color accent: Theme.accent
    readonly property bool has: Media.player !== null && Media.title !== ""
    radius: 14
    color: Palettes.alpha(Theme.p.bar, 0.36)
    border.width: 1; border.color: Theme.tint(0.05)
    Component.onCompleted: { Media.consumers++; Media.sync("") }
    // The cover, from local files only: a player's web address is never fetched while the screen is locked. The shell
    // keeps a copy of every cover in its cache (services/Media.qml cacheCover, same name): it is used for a web address
    // or for a file SafeFile refuses, and on a new track it is looked up again a few seconds later.
    readonly property string art: Media.art
    SafeFile { id: cover; paths: card.art === "" ? [] : [P.localPath(card.art), Media.coverDir + "/" + Qt.md5(card.art) + ".img"].filter(p => p) }
    onArtChanged: coverLater.restart()
    Timer { id: coverLater; interval: 4000; onTriggered: if (cover.url === "") cover.look() }
    Component.onDestruction: Media.consumers--

    // values only: the bars are drawn below, bass at both ends
    Spectrum { id: sound; visible: false; width: 60; height: 4; bands: 15; fps: 30; active: Media.playing && card.visible && Config.animations }
    Row {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 9; rightMargin: 9; bottomMargin: 1 }
        height: 34
        spacing: 3
        visible: sound.active
        Repeater {
            model: sound.bands * 2
            delegate: Rectangle {
                required property int index
                readonly property int band: index < sound.bands ? index : sound.bands * 2 - 1 - index
                readonly property real v: sound.values.length > band ? sound.values[band] : 0
                anchors.bottom: parent.bottom
                width: (card.width - 18 - (sound.bands * 2 - 1) * 3) / (sound.bands * 2)
                height: Math.max(1, v * 34)
                topLeftRadius: 2; topRightRadius: 2
                color: Qt.alpha(card.accent, 0.2 + 0.3 * v)
            }
        }
    }

    ClippingRectangle {
        x: 14; anchors.verticalCenter: parent.verticalCenter
        width: 50; height: 50; radius: 25
        color: Theme.tint(0.05)
        CoverArt { anchors.fill: parent; source: card.has && card.visible ? cover.url : ""; size: 100 }
    }
    readonly property string track: has ? Media.title : ""
    onTrackChanged: retitle.restart()
    NumberAnimation { id: retitle; target: words; property: "come"; from: 0; to: 1; duration: Theme.dur(280); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
    Column {
        id: words
        property real come: 1
        opacity: come
        transform: Translate { y: (1 - words.come) * 8 }
        anchors { left: parent.left; leftMargin: 79; right: buttons.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
        spacing: 2
        Text {
            width: parent.width; elide: Text.ElideRight
            textFormat: Text.PlainText; text: card.has ? Media.title : (card.en ? "Nothing playing" : "Nada tocando"); color: Theme.foreground
            font.family: Theme.font; font.pixelSize: 13; font.weight: Font.Bold
        }
        Text {
            visible: card.has && text !== ""
            width: parent.width; elide: Text.ElideRight
            textFormat: Text.PlainText; text: Media.artist; color: Theme.grayLight
            font.family: Theme.font; font.pixelSize: 11
        }
        Text {
            visible: card.has && Media.length > 0
            textFormat: Text.PlainText; text: P.mmss(Media.position) + " / " + P.mmss(Media.length); color: Theme.foreground
            font.family: Theme.font; font.pixelSize: 11; font.weight: Font.Bold
        }
    }

    component Key: Rectangle {
        id: k
        property string glyph: ""
        signal activated()
        width: 28; height: 28; radius: 8
        color: keyMouse.containsMouse ? Theme.tint(0.2) : Theme.tint(0.1)
        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
        scale: keyMouse.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Theme.dur(130); easing.type: Easing.OutCubic } }
        Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: k.glyph; color: Theme.foreground; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
        MouseArea { id: keyMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: k.activated() }
    }
    Row {
        id: buttons
        visible: card.has
        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
        spacing: 4
        Key { anchors.verticalCenter: parent.verticalCenter; glyph: Theme.g(0xf04ae); onActivated: Media.previous() }
        Key { width: 31; height: 31; glyph: Theme.g(Media.playing ? 0xf03e4 : 0xf040a); onActivated: Media.toggle() }
        Key { anchors.verticalCenter: parent.verticalCenter; glyph: Theme.g(0xf04ad); onActivated: Media.next() }
    }
}
