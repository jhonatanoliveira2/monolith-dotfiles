import QtQuick
import "../core"

// A hoverable module of the bar (the equivalent of a Waybar module box). On a vertical bar (left / right)
// its content stacks into a column and the box spans the bar's width.
Item {
    id: root
    default property alias content: row.data
    property bool active: false
    property bool alert: false           // highlighted background (low battery, hot CPU, …)
    property int pad: Theme.barPad
    // A menu opened by a click grabs the pointer (HyprlandFocusGrab): while it is open the bar gets no leave
    // event, so containsMouse can stay true after the pointer left and the menu closed. Any menu change marks the
    // hover as stale until the pointer really moves over the item again.
    property bool stale: false
    readonly property bool hovered: mouse.containsMouse && !stale
    function markStale() { if (mouse.containsMouse) stale = true }
    property alias spacing: row.columnSpacing
    readonly property bool vertical: Settings.barVertical
    signal clicked(var mouse)
    signal scrolled(var wheel)

    implicitWidth: vertical ? Theme.barSize : row.implicitWidth + pad * 2
    implicitHeight: vertical ? row.implicitHeight + pad * 2 + 6 : Theme.barSize

    readonly property Item plate: plateRect
    // the plate and the content move together: a press scales the whole button (default theme); the Nothing theme
    // keeps its own press, the content alone
    Item {
        id: face
        anchors.fill: parent
        scale: mouse.pressed && !Theme.nothing ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }

        Rectangle {
            id: plateRect
            anchors.fill: parent
            anchors.topMargin: root.vertical ? 0 : Theme.barPlateInset
            anchors.bottomMargin: root.vertical ? 0 : Theme.barPlateInset
            anchors.leftMargin: root.vertical ? Theme.barPlateInset : 0
            anchors.rightMargin: root.vertical ? Theme.barPlateInset : 0
            // default theme: a capsule, like the workspace pill and the capsule bar; Nothing: as it was
            radius: Theme.nothing ? 4 : Math.min(width, height) / 2
            color: mouse.pressed ? BarTheme.pressed
                 : root.active ? BarTheme.selected
                 : root.hovered ? BarTheme.hover
                 : root.alert ? BarTheme.critical
                 : "transparent"
            // default theme: an alert (low battery, hot CPU) also gets a thin ring, so it never reads as a hover
            border.width: !Theme.nothing && root.alert && !root.active && !root.hovered && !mouse.pressed ? 1 : 0
            border.color: Qt.alpha(BarTheme.foreground, 0.3)
            // default theme: quick in (the pointer arrived), a little slower out (no flicker crossing the bar)
            Behavior on color {
                ColorAnimation {
                    duration: Theme.nothing ? Theme.dur(120)
                            : Theme.dur(mouse.pressed || root.active || root.hovered ? 90 : 160)
                    easing.type: Theme.nothing ? Easing.Linear : Easing.OutCubic
                }
            }
        }
        // a row on horizontal bars, a centered column on vertical ones
        Grid {
            id: row
            anchors.centerIn: parent
            columns: root.vertical ? 1 : 64
            columnSpacing: Theme.barIconGap
            rowSpacing: 2
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter
            scale: mouse.pressed && Theme.nothing ? 0.96 : 1
            Behavior on scale { NumberAnimation { duration: Theme.dur(90); easing.type: Easing.OutCubic } }
        }
    }
    Connections {
        target: Popups
        // later, not now: a hover that opens a menu changes `current` while `hovered` itself is being updated
        // (MenuButton), and setting `stale` inside that change was a binding loop on `hovered`
        function onCurrentChanged() { if (mouse.containsMouse) Qt.callLater(root.markStale) }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: m => root.clicked(m)
        onPositionChanged: root.stale = false
        onEntered: root.stale = false
        onWheel: w => root.scrolled(w)
    }
}
