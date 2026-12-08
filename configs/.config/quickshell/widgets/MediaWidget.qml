import QtQuick
import "../core"
import "../services"
import "../components"

// Media widget: cover, title / artist, progress and controls of the current player. Options: cover, progress,
// controls (the controls drop when compact).
Item {
    id: root
    property real k: 1                  // size factor (WidgetHost: the instance's size against the type's)
    property string layout: "normal"    // compact / normal / expanded (Widgets.dims)
    property var options: ({})         // the instance's options (Widgets.types[].options)
    readonly property bool cover: options.cover !== false
    readonly property bool progress: options.progress !== false
    readonly property bool controls: options.controls !== false && layout !== "compact"
    Component.onCompleted: { Media.consumers++; Media.sync() }
    Component.onDestruction: Media.consumers--
    Txt { visible: Media.player === null; anchors.centerIn: parent; text: Settings.language === "en" ? "Nothing playing" : "Nada tocando"; color: Theme.grayMid }
    CoverArt { id: cover; visible: Media.player !== null && root.cover; anchors.verticalCenter: parent.verticalCenter; width: root.cover ? Math.round(72 * root.k) : 0; height: width; size: 192; source: Media.art }
    Column {
        visible: Media.player !== null
        anchors { left: cover.right; leftMargin: root.cover ? Math.round(12 * root.k) : 0; right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 4
        Txt { width: parent.width; text: Media.title; color: Theme.white; font.pixelSize: Math.round(Theme.fontSize * root.k); elide: Text.ElideRight }
        Txt { width: parent.width; text: Media.artist; color: Theme.grayMid; font.pixelSize: Math.round(Theme.fontSize * root.k); font.bold: false; elide: Text.ElideRight }
        DotMeter { visible: Theme.nothing && root.progress; width: parent.width; dot: Math.round(4 * root.k); value: Media.progress }
        Rectangle {
            visible: !Theme.nothing && root.progress
            width: parent.width; height: 3; radius: 1.5; color: Theme.grayDark
            Rectangle { width: parent.width * Media.progress; height: parent.height; radius: 1.5; color: Theme.accent }
        }
        Row {
            visible: root.controls
            spacing: 4
            Btn { compact: true; icon: Theme.glyph.prev; onActivated: Media.previous() }
            Btn { compact: true; icon: Media.playing ? Theme.glyph.pause : Theme.glyph.play; active: Media.playing; onActivated: Media.toggle() }
            Btn { compact: true; icon: Theme.glyph.next; onActivated: Media.next() }
        }
    }
}
