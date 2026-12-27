import QtQuick
import "../core"

// Square button used inside menus. `confirm: true` asks for a second click (destructive actions).
Rectangle {
    id: root
    property string text: ""
    property string icon: ""
    property bool active: false
    property bool confirm: false
    property bool armed: false
    property bool compact: false
    signal activated()
    readonly property string caption: armed ? "?" : text      // what follows the icon

    // an icon alone is centred, in a button as wide as if the two spaces of "icon  text" were still there
    implicitWidth: (icon && !caption ? iconOnly : label).implicitWidth + 20
    implicitHeight: compact ? 26 : 30
    radius: Theme.radius
    color: mouse.pressed ? Theme.pressed : active ? Theme.selected : mouse.containsMouse ? Theme.hover : "transparent"
    border.width: 1
    border.color: active ? Theme.accent : Theme.line
    Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
    Behavior on border.color { ColorAnimation { duration: Theme.dur(100) } }

    Text {
        textFormat: Text.PlainText
        id: label
        anchors.centerIn: parent
        text: root.icon + (root.icon && root.caption ? "  " : "") + root.caption
        color: root.active || root.armed ? Theme.white : Theme.grayLight
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        font.bold: true
    }
    Text { id: iconOnly; visible: false; textFormat: Text.PlainText; font: label.font; text: root.icon + "  " }
    Timer { id: disarm; interval: 2500; onTriggered: root.armed = false }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            if (root.confirm && !root.armed) { root.armed = true; disarm.restart(); return }
            root.armed = false
            root.activated()
        }
    }
}
