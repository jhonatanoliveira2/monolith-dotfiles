import QtQuick
import Quickshell
import "../core"
import "../services"
import "../components"

// Network menu of the bar: the everyday things only - Wi-Fi on / off, the current link (disconnect, reconnect),
// the networks in range (a click connects; a new secured network asks for its password right in its row; a
// right click forgets a saved one), a fresh scan. Saved networks, auto-connect, priorities, passwords and the
// link's details live in Settings > Network (the last button). Everything goes through services/Net.qml.
MenuWindow {
    id: win
    menu: "network"
    hoverScroll: true
    panelWidth: 380
    maxHeight: 580

    Column {
        id: col
        width: parent.width
        spacing: 2
        property string pending: ""          // ssid waiting for its password
        Component.onCompleted: Net.scan()
        // keep the scanner alive while the menu is open (it stops by itself 30 s after closing)
        Timer { interval: 20000; repeat: true; running: true; onTriggered: Net.scan() }


        // ── Wi-Fi switch ──
        ToggleRow { visible: Net.hasWifi; width: parent.width; icon: Theme.glyph.wifi; label: "Wi-Fi"; checked: Net.wifiEnabled; onToggled: c => Net.setWifi(c) }
        Txt { visible: Net.hasWifi && Net.wifiEnabled && !Net.wifiHardware; width: parent.width; leftPadding: 10; text: Strings.t("wifiHwOff"); color: Theme.grayMid; font.pixelSize: Theme.small }

        // ── current link ──
        Rectangle {
            width: parent.width; height: 52
            radius: Theme.radius
            color: Theme.tint(0.035)
            border.width: 1; border.color: Theme.line
            Item {
                id: st
                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                width: 20; height: 20
                WifiIcon {
                    visible: Net.kind === "wifi"
                    anchors.centerIn: parent; size: 20; level: Net.signalLevel
                    color: Net.status === "online" ? Theme.foreground : Theme.grayMid; dimColor: Theme.tint(0.16)
                }
                Txt {
                    visible: Net.kind !== "wifi"
                    anchors.centerIn: parent
                    font.pixelSize: 18
                    text: Net.status === "disconnected" ? Theme.glyph.offline : Net.status === "online" ? Theme.glyph.wired : Theme.glyph.wiredOff
                    color: Net.status === "online" ? Theme.foreground : Theme.grayMid
                }
            }
            Column {
                anchors { left: st.right; leftMargin: 11; right: acts.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                Txt { width: parent.width; text: Net.connection || Strings.t("netPhaseIdle"); color: Net.connected ? Theme.white : Theme.grayLight }
                Txt {
                    width: parent.width; font.pixelSize: Theme.small; font.bold: false; color: Theme.grayMid
                    text: Net.phase === "connecting" ? Strings.t("netPhaseConnecting") + "  " + Net.pendingSsid
                        : Net.phase === "disconnecting" ? Strings.t("netPhaseDisconnecting")
                        : (Net.status === "online" ? Strings.t("online") : Net.status === "nointernet" ? Strings.t("nointernet") : Strings.t("disconnected"))
                          + (Net.device ? "  ·  " + Net.device : "")
                }
            }
            Row {
                id: acts
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                spacing: 4
                // a connection attempt can be stopped; a link can be dropped; a Wi-Fi without a link can try again
                Btn { visible: Net.busy; compact: true; text: Strings.t("cancel"); onActivated: Net.cancel() }
                Btn { visible: !Net.busy && Net.connected; compact: true; text: Strings.t("disconnect"); onActivated: Net.disconnect() }
                Btn { visible: !Net.busy && Net.nm && Net.hasWifi && Net.wifiEnabled && Net.kind !== "wired"; compact: true; icon: Theme.glyph.refresh
                      text: Net.kind === "wifi" ? "" : Strings.t("reconnect"); onActivated: Net.reconnect() }
            }
        }
        Txt { visible: Net.message !== ""; width: parent.width; leftPadding: 10; rightPadding: 10; topPadding: 4; text: Net.message; color: Theme.foreground; font.pixelSize: Theme.small; wrapMode: Text.Wrap; elide: Text.ElideNone }

        // ── networks in range ──
        Section { width: parent.width; text: Strings.t("networks"); visible: Net.hasWifi && Net.wifiEnabled }
        Txt {
            visible: Net.hasWifi && Net.wifiEnabled && Net.networks.length === 0
            width: parent.width; leftPadding: 10; topPadding: 6; bottomPadding: 6
            text: Net.scanning ? Strings.t("netPhaseScanning") : Strings.t("netNoNetworks")
            color: Theme.grayMid; font.bold: false
        }
        Repeater {
            // by name, as in Settings > Network: a scan must not make the row again while a password is typed
            model: ScriptModel { values: Net.hasWifi && Net.wifiEnabled ? Net.networks.map(n => n.ssid) : [] }
            delegate: Column {
                id: entry
                required property string modelData
                property var last: ({ ssid: modelData, signal: 0, secure: true, active: false, known: false, busy: false, obj: null })
                readonly property var net: Net.networks.find(n => n.ssid === modelData) || last
                width: col.width
                NetRow { width: col.width; net: entry.net; pending: col.pending; onAskPassword: ssid => col.pending = ssid }
                // password for a new secured network, in its own row
                Rectangle {
                    visible: col.pending === entry.net.ssid
                    width: parent.width; height: 36
                    radius: Theme.radius
                    color: "transparent"; border.width: 1; border.color: pw.activeFocus ? Theme.accent : Theme.line
                    onVisibleChanged: if (visible) { pw.text = ""; pw.echoMode = TextInput.Password; pw.forceActiveFocus() } else pw.text = ""
                    TextInput {
                        id: pw
                        anchors { left: parent.left; leftMargin: 11; right: eye.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        echoMode: TextInput.Password
                        color: Theme.white; selectionColor: Theme.grayMid
                        font.family: Theme.font; font.pixelSize: Theme.fontSize
                        clip: true
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                        Keys.onReturnPressed: go.activated()
                        Keys.onEscapePressed: { text = ""; col.pending = "" }
                        Txt { visible: pw.text === ""; anchors.verticalCenter: parent.verticalCenter; text: Strings.t("password"); color: Theme.grayMid; font.bold: false }
                    }
                    Txt {
                        id: eye
                        anchors { right: go.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: Theme.g(pw.echoMode === TextInput.Password ? 0xf06e : 0xf070)
                        color: Theme.grayMid
                        MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                                    onClicked: pw.echoMode = pw.echoMode === TextInput.Password ? TextInput.Normal : TextInput.Password }
                    }
                    Btn { id: go; compact: true; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } text: Strings.t("connect")
                          onActivated: { if (pw.text === "") return; Net.connectTo(entry.net.ssid, pw.text); pw.text = ""; col.pending = "" } }
                }
            }
        }

        Item { width: 1; height: 6 }
        Flow {
            width: parent.width; spacing: 4
            Btn { visible: Net.hasWifi && Net.wifiEnabled; text: Net.scanning ? Strings.t("scanning") : Strings.t("rescan"); icon: Theme.glyph.refresh; active: Net.scanning; onActivated: Net.scan(true) }
            Btn { text: Strings.t("netSettings"); icon: Theme.glyph.cog; onActivated: Popups.openApp("network") }
        }
    }
}
