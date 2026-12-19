import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "../core"

// Tray icons: a row, or a column on a vertical bar. Default theme: each icon gets the modules' capsule plate on
// hover and the same press; Nothing theme: the icons alone, brightening on hover, as it always was. The right button
// opens the app's menu (menus/TrayMenu.qml); the icon keeps its hover look while the menu is open.
Grid {
    id: root
    property var window: null
    readonly property bool vertical: Settings.barVertical
    columns: vertical ? 1 : 64
    readonly property bool plates: !Theme.nothing
    spacing: plates ? 2 : 6
    horizontalItemAlignment: Grid.AlignHCenter
    verticalItemAlignment: Grid.AlignVCenter
    Repeater {
        model: SystemTray.items
        delegate: Item {
            required property var modelData
            id: cell
            width: root.vertical ? Theme.barSize : root.plates ? 26 : 18
            height: root.vertical ? (root.plates ? 26 : 22) : Theme.barSize
            readonly property bool open: Popups.current === "tray" && Popups.trayItem === modelData
                                         && root.window !== null && Popups.screenName === root.window.screenName
            // an open menu grabs the pointer and the bar can miss the leave event (see components/BarItem.qml)
            property bool stale: false
            readonly property bool lit: open || (ma.containsMouse && !stale)
            function markStale() { if (ma.containsMouse) stale = true }
            Connections { target: Popups; function onCurrentChanged() { if (ma.containsMouse) Qt.callLater(cell.markStale) } }
            opacity: lit || root.plates ? 1 : 0.85
            Behavior on opacity { NumberAnimation { duration: Theme.dur(100) } }
            Item {
                anchors.fill: parent
                scale: ma.pressed && root.plates ? 0.94 : 1
                Behavior on scale { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
                Rectangle {
                    visible: root.plates
                    anchors.centerIn: parent
                    width: root.vertical ? parent.width - 2 * Theme.barPlateInset : parent.width
                    height: root.vertical ? parent.height : parent.height - 2 * Theme.barPlateInset
                    radius: Math.min(width, height) / 2
                    color: ma.pressed ? BarTheme.pressed : cell.lit ? BarTheme.hover : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.dur(cell.lit ? 90 : 160); easing.type: Easing.OutCubic } }
                }
                IconImage { anchors.centerIn: parent; implicitSize: 16; source: cell.modelData.icon }
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onPositionChanged: cell.stale = false
                onEntered: cell.stale = false
                onClicked: m => {
                    if (m.button === Qt.LeftButton) modelData.activate()
                    else if (m.button === Qt.MiddleButton) modelData.secondaryActivate()
                    else if (modelData.hasMenu && root.window) Popups.toggleTray(modelData, root.window.screenName, cell)
                }
                onWheel: w => modelData.scroll(w.angleDelta.y, false)
            }
        }
    }
}
