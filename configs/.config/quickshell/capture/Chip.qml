import QtQuick
import "../core"
import "../services"

// One choice on a Pill: the active one is a white chip with black text (Nothing) or an accent chip (default).
Rectangle {
    id: chip
    property string text: ""
    property bool on: false
    property bool dot: false              // a red dot before the text (the record mode)
    property int pad: 34                  // room around the text (the clipboard's smaller chips)
    signal clicked
    width: label.implicitWidth + (dot ? 16 : 0) + pad
    height: 36
    radius: Theme.nothing ? height / 2 : Theme.radius
    color: on ? (Theme.nothing ? "#ffffff" : Theme.accent) : mouse.containsMouse ? Theme.hover : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    Row {
        anchors.centerIn: parent
        spacing: 8
        Rectangle {
            visible: chip.dot
            anchors.verticalCenter: parent.verticalCenter
            width: 8; height: 8; radius: Theme.nothing ? 4 : 1
            color: Capture.recColor
        }
        Text {
            textFormat: Text.PlainText
            id: label
            text: chip.text
            color: chip.on ? (Theme.nothing ? "#000000" : Theme.onAccent) : Theme.grayLight
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: chip.on ? Font.DemiBold : Font.Normal
            font.capitalization: Theme.nothing ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: Theme.nothing ? 2 : 0.3
        }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.clicked() }
}
