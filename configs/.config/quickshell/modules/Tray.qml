import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "../core"

// Tray icons: a row, or a column on a vertical bar. The right button opens the app's menu (menus/TrayMenu.qml);
// the icon keeps its hover look while the menu is open.
Grid {
    id: root
    property var window: null
    readonly property bool vertical: Settings.barVertical
    columns: vertical ? 1 : 64
    spacing: 6
    horizontalItemAlignment: Grid.AlignHCenter
    verticalItemAlignment: Grid.AlignVCenter
    Repeater {
        model: SystemTray.items
        delegate: Item {
            required property var modelData
            id: cell
            width: root.vertical ? Theme.barSize : 18
            height: root.vertical ? 22 : Theme.barSize
            readonly property bool open: Popups.current === "tray" && Popups.trayItem === modelData
                                         && root.window !== null && Popups.screenName === root.window.screenName
            // an open menu grabs the pointer and the bar can miss the leave event (see components/BarItem.qml)
            property bool stale: false
            readonly property bool lit: open || (ma.containsMouse && !stale)
            function markStale() { if (ma.containsMouse) stale = true }
            Connections { target: Popups; function onCurrentChanged() { if (ma.containsMouse) Qt.callLater(cell.markStale) } }
            opacity: lit ? 1 : 0.85
            Behavior on opacity { NumberAnimation { duration: Theme.dur(100) } }
            IconImage { anchors.centerIn: parent; implicitSize: 16; source: modelData.icon }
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
