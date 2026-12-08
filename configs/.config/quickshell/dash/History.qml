import QtQuick
import "../core"
import "../components"

// Bar graph of the last samples (0..max), oldest on the left: columns of LEDs in the Nothing theme (unlit ones
// make the faint matrix), solid bars otherwise. `slots` keeps the width of each bar fixed while the history
// fills up; samples below 0 (unknown) are drawn empty.
Item {
    id: g
    property var values: []
    property real max: 100
    property int slots: 20
    property real gap: Theme.nothing ? 3 : 2
    property real dot: 5                    // LED size (Nothing theme): one column of LEDs per sample
    readonly property real barW: Math.max(1, (width - gap * (slots - 1)) / slots)
    readonly property var shown: {
        const v = Array.from(values || []).slice(-slots)
        return new Array(slots - v.length).fill(-1).concat(v)
    }
    Row {
        anchors.fill: parent
        spacing: g.gap
        Repeater {
            model: g.shown
            delegate: Item {
                required property var modelData
                readonly property real f: modelData < 0 ? 0 : Math.min(1, modelData / Math.max(1, g.max))
                width: g.barW; height: g.height
                DotMeter {
                    visible: Theme.nothing
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: parent.height; width: g.dot
                    vertical: true
                    dot: g.dot; gap: g.gap
                    value: parent.f
                    offColor: Palettes.alpha("#ffffff", 0.09)
                }
                Rectangle {
                    visible: !Theme.nothing
                    anchors.fill: parent
                    radius: Math.min(width / 2, 2)
                    color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)
                }
                Rectangle {
                    visible: !Theme.nothing
                    anchors.bottom: parent.bottom
                    radius: Math.min(width / 2, 2)
                    width: parent.width; height: Math.max(2, parent.height * parent.f)
                    color: Theme.accent
                    opacity: 0.35 + 0.65 * parent.f
                }
            }
        }
    }
}
