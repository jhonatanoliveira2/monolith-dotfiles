import QtQuick
import "../core"
import "../components"

// A padlock on a small LED matrix (Nothing lock screen, lock/LockNothing.qml). `power` 0 -> 1 lights it row by row
// from the bottom; `shut` past the middle drops the shackle two rows, at once: LEDs switch, they do not slide.
Grid {
    id: m
    property real power: 1
    property real shut: 1
    readonly property bool closed: shut >= 0.5
    readonly property var body: ["###########", "###########", "#####.#####", "#####.#####", "###########", "###########"]
    readonly property var rows: (closed
        ? ["...........", "...........", "...#####...", "..#.....#..", "..#.....#..", "..#.....#.."]
        : ["...#####...", "..#.....#..", "..#.....#..", "..#.....#..", "..#........", "..#........"]).concat(body)
    columns: 11
    spacing: 3
    Repeater {
        model: 12 * 11
        delegate: Led {
            required property int index
            readonly property int row: Math.floor(index / 11)
            width: 6; height: 6
            lit: m.power * 12 >= 12 - row && m.rows[row][index % 11] === "#"
        }
    }
}
