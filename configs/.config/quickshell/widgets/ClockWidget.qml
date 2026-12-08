import QtQuick
import "../core"
import "../components"

// Clock widget: time (seconds smaller) and the full date. Options: seconds, date; compact drops the date.
Item {
    id: root
    property date now: new Date()
    property real k: 1                  // size factor (WidgetHost: the instance's size against the type's)
    property string layout: "normal"    // compact / normal / expanded (Widgets.dims)
    property var options: ({})         // the instance's options (Widgets.types[].options)
    readonly property bool seconds: options.seconds !== false
    readonly property bool date: options.date !== false && layout !== "compact"
    readonly property var loc: Qt.locale(Settings.language === "en" ? "en_US" : "pt_BR")
    Timer { interval: 1000; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.now = new Date() }
    Column {
        anchors.centerIn: parent
        spacing: 2
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 2
            Txt { id: big; text: Qt.formatTime(root.now, Settings.clock24 ? "HH:mm" : "h:mm"); font.pixelSize: Math.round(52 * root.k); color: Theme.white
                  font.family: Theme.fontDot; font.weight: Theme.nothing && Nothing.hasDot ? Font.Black : Font.Bold }
            Txt { visible: root.seconds; y: big.baselineOffset - baselineOffset; text: Qt.formatTime(root.now, ":ss"); font.pixelSize: Math.round(20 * root.k); color: Theme.grayMid
                  font.family: Theme.fontDot }
        }
        Txt { visible: root.date; anchors.horizontalCenter: parent.horizontalCenter; text: root.loc.toString(root.now, "dddd, d MMMM"); color: Theme.foreground; font.pixelSize: Math.round(Theme.fontSize * root.k); font.bold: false }
    }
}
