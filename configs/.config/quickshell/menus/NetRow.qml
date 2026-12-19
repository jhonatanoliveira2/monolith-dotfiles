import QtQuick
import "../core"
import "../services"
import "../components"

// One network of the bar's network menu (menus/NetworkMenu.qml): drawn signal waves, name, state; a click
// connects (or asks for the password of a new secured network, through askPassword), a right click forgets a
// saved one. Its own file, not an inline component: a shell updated in place (a reload over the old files) did
// not resolve the inline type ("NetRow is not a type").
Rectangle {
    id: row
    required property var net
    property string pending: ""              // the menu's row waiting for a password
    signal askPassword(string ssid)          // "" closes the password row
    readonly property bool connecting: net.busy || (Net.busy && Net.pendingSsid === net.ssid)
    height: 42
    radius: Theme.radius
    color: rowMouse.pressed ? Theme.pressed : rowMouse.containsMouse ? Theme.hover : "transparent"
    border.width: 1
    border.color: net.active ? Theme.selectedBorder : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
    WifiIcon {
        id: waves
        anchors { left: parent.left; leftMargin: 11; verticalCenter: parent.verticalCenter }
        size: 17
        level: row.net.signal >= 75 ? 4 : row.net.signal >= 50 ? 3 : row.net.signal >= 25 ? 2 : 1
        color: row.net.active ? Theme.white : Theme.grayLight
        dimColor: Theme.tint(0.14)
        opacity: row.connecting ? 0.5 : 1
        SequentialAnimation on opacity {
            running: row.connecting && Config.animations
            loops: Animation.Infinite
            NumberAnimation { to: 1; duration: 450; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.35; duration: 450; easing.type: Easing.InOutSine }
        }
    }
    Column {
        anchors { left: waves.right; leftMargin: 11; right: tail.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        Txt { width: parent.width; text: row.net.ssid; color: row.net.active ? Theme.white : Theme.grayLight }
        Txt {
            width: parent.width
            font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid
            text: row.connecting ? Strings.t("netPhaseConnecting")
                : row.net.active ? Strings.t("connected")
                : [row.net.known ? Strings.t("saved") : "",
                   row.net.obj ? Net.securityLabel(row.net.obj.security) : row.net.secure ? Strings.t("secured") : Strings.t("open")].filter(x => x).join("  ·  ")
        }
    }
    Row {
        id: tail
        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
        spacing: 8
        Txt { visible: row.net.secure; text: Theme.glyph.lock; color: Theme.grayMid; font.pixelSize: Theme.small; anchors.verticalCenter: parent.verticalCenter }
        Txt { text: row.net.signal + "%"; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => {
            if (m.button === Qt.RightButton) { if (row.net.known) Net.forget(row.net.ssid); return }
            if (row.net.active || row.connecting) return
            if (row.net.obj && Net.enterprise(row.net.obj.security) && !row.net.known) { Net.message = Strings.t("netEnterprise"); return }
            if (row.net.known || !row.net.secure) { row.askPassword(""); Net.connectTo(row.net.ssid, "") }
            else row.askPassword(row.pending === row.net.ssid ? "" : row.net.ssid)
        }
    }
}
