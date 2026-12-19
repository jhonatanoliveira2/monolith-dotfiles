import QtQuick
import "../core"

// A module's number and its unit (42 %, 61 °) in the bar. Default theme: the unit is drawn apart, one tone dimmer
// than the number, so a row of readings scans as values rather than one long string. Nothing theme: a single
// string, as it always was. `color` is the number's; a muted module (volume muted, Bluetooth off) passes grayMid.
Row {
    id: v
    property string value: ""
    property string unit: ""
    property color color: BarTheme.grayLight
    property int size: Theme.fontSize
    readonly property bool split: !Theme.nothing && unit !== ""
    // optical: the monospace cell centres a narrow "°" with wide empty sides, so it is pulled in to sit on the number
    spacing: unit === "°" ? -2 : 0
    BarTxt { text: v.split ? v.value : v.value + v.unit; color: v.color; font.pixelSize: v.size }
    BarTxt { visible: v.split; text: v.unit; color: BarTheme.grayMid; font.pixelSize: v.size }
}
