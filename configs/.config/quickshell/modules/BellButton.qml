import QtQuick
import "../core"
import "../services"
import "../components"

// Default theme, horizontal bar: the count sits in a small pill, and do-not-disturb shows the crossed bell alone.
// Nothing theme and vertical bar: the plain number, as it always was.
MenuButton {
    id: root
    menu: "notifications"
    readonly property bool refined: !Theme.nothing && !root.vertical
    onAlt: m => { if (m.button === Qt.MiddleButton) Settings.dnd = !Settings.dnd }
    BarTxt { text: Settings.dnd ? Theme.glyph.bellOff : Theme.glyph.bell; color: Settings.dnd ? BarTheme.grayMid : BarTheme.grayLight; font.pixelSize: Theme.barIcon }
    BarTxt { visible: !root.refined && Notifs.count > 0; text: Notifs.count; color: BarTheme.foreground }
    Rectangle {
        visible: root.refined && !Settings.dnd && Notifs.count > 0
        width: Math.max(height, count.implicitWidth + 8)     // a circle for one digit
        height: 16
        radius: height / 2
        color: BarTheme.foreground
        BarTxt {
            id: count
            anchors.centerIn: parent
            text: Notifs.count > 99 ? "99+" : Notifs.count
            color: BarTheme.framed ? BarTheme.bg : BarTheme.onForeground     // onForeground stays black in frame style
            font.pixelSize: 10
            font.weight: Font.Bold
        }
    }
}
