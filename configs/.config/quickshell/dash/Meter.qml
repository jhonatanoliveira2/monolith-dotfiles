import QtQuick
import "../core"
import "../components"

// Horizontal progress (0..1): a row of LEDs in the Nothing theme, a thin continuous bar otherwise.
Item {
    id: m
    property real value: 0
    property real dot: 5
    implicitHeight: Theme.nothing ? dot : 3
    DotMeter {
        visible: Theme.nothing
        width: parent.width; anchors.verticalCenter: parent.verticalCenter
        dot: m.dot; value: m.value
    }
    Rectangle {
        visible: !Theme.nothing
        width: parent.width; height: 3; radius: 1.5; anchors.verticalCenter: parent.verticalCenter
        color: Theme.grayDark
        Rectangle { width: parent.width * Math.max(0, Math.min(1, m.value)); height: parent.height; radius: 1.5; color: Theme.accent }
    }
}
