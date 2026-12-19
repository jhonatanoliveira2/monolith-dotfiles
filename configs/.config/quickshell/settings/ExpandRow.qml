import QtQuick
import "../core"
import "../components"

// A list row that opens in place to show its options (a saved network, a Bluetooth device): a header
// with icon, title and status, and the page's own controls below it. Height follows the content.
Rectangle {
    id: row
    default property alias body: opts.data
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool expanded: false
    property bool selected: false            // the active network / a connected device
    property bool busy: false                // an operation is running on it
    signal toggled()

    height: head.height + (expanded ? opts.implicitHeight + 14 : 0)
    radius: Nothing.active ? 16 : Theme.radius + 2
    color: expanded ? (Nothing.active ? Nothing.surface : Theme.tint(0.03)) : headMouse.containsMouse ? Theme.hover : "transparent"
    border.width: 1
    border.color: selected ? (Nothing.active ? Nothing.ink : Theme.selectedBorder) : (Nothing.active ? Nothing.line : Theme.line)
    clip: true
    Behavior on height { NumberAnimation { duration: Theme.dur(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }

    Item {
        id: head
        width: parent.width; height: 50
        Txt { id: ic; anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter } width: 22
              text: row.icon; color: row.selected ? Theme.white : Theme.grayMid; font.pixelSize: 16
              opacity: row.busy ? 0.45 : 1
              SequentialAnimation on opacity {   // only while an operation runs
                  running: row.busy && Config.animations; loops: Animation.Infinite   // animations off: the dim alone
                  NumberAnimation { to: 0.35; duration: Theme.dur(520); easing.type: Easing.InOutSine }
                  NumberAnimation { to: 1; duration: Theme.dur(520); easing.type: Easing.InOutSine }
              } }
        Column {
            anchors { left: ic.right; leftMargin: 10; right: chev.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 1
            Txt { width: parent.width; text: row.title; color: row.selected ? Theme.white : Theme.grayLight }
            Txt { width: parent.width; text: row.subtitle; visible: text !== ""; font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid }
        }
        Txt { id: chev; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
              text: Theme.g(0xf078); color: Theme.grayMid; font.pixelSize: Theme.small
              rotation: row.expanded ? 180 : 0
              Behavior on rotation { NumberAnimation { duration: Theme.dur(200); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } } }
        MouseArea { id: headMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: row.toggled() }
    }
    Column {
        id: opts
        visible: row.expanded || row.height > head.height + 1
        x: 14; y: head.height; width: parent.width - 28
        spacing: 10
        Rectangle { width: parent.width; height: 1; color: Nothing.active ? Nothing.line : Theme.line }
    }
}
