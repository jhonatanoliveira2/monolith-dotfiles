import QtQuick
import "../core"
import "../services"
import "../components"

// Settings > Network: everything the bar's menu leaves out. The current link with its details (addresses, DNS,
// the radio's channel, band, rate and security), Wi-Fi on / off, the networks in range (connect, password,
// forget), and the saved networks NetworkManager keeps (in range or not): auto-connect, priority, the stored
// password on request, a new password, forget. All through services/Net.qml; profile changes the system owns
// ask polkit, answered by the shell's own dialog.
Column {
    id: root
    spacing: 8
    property string pending: ""          // ssid waiting for a password: a new network in range ("<ssid>"), a saved one ("saved:<ssid>")
    property string open: ""             // uuid of the saved network whose options are shown

    Component.onCompleted: { Net.scan(); Net.refreshInfo(); Net.wantProfiles(true) }
    Component.onDestruction: Net.wantProfiles(false)
    Timer { interval: 20000; repeat: true; running: true; onTriggered: Net.scan() }   // keep scanning while the page is open

    // ── the current link ──
    CatHeader { width: parent.width; first: true; text: Labels.t("cat_netStatus") }
    Panel {
        width: root.width
        Item {
            width: parent.width; height: 40
            Item {
                id: st
                width: 26; height: 26
                anchors.verticalCenter: parent.verticalCenter
                WifiIcon { visible: Net.kind === "wifi"; anchors.centerIn: parent; size: 24; level: Net.signalLevel; color: Theme.foreground; dimColor: Theme.tint(0.16) }
                Txt { visible: Net.kind !== "wifi"; anchors.centerIn: parent; font.pixelSize: 22
                      text: Net.status === "disconnected" ? Theme.glyph.offline : Theme.glyph.wired; color: Net.connected ? Theme.foreground : Theme.grayMid }
            }
            Column {
                anchors { left: st.right; leftMargin: 14; right: acts.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                Txt { width: parent.width; color: Theme.white; font.pixelSize: 15; text: Net.connection || Strings.t("netPhaseIdle") }
                Txt {
                    width: parent.width; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false
                    text: Net.phase === "connecting" ? Strings.t("netPhaseConnecting") + "  " + Net.pendingSsid
                        : Net.phase === "disconnecting" ? Strings.t("netPhaseDisconnecting")
                        : Strings.t(Net.status) + (Net.device ? "  ·  " + Net.device : "")
                }
            }
            Row {
                id: acts
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 6
                Btn { visible: Net.busy; compact: true; text: Strings.t("cancel"); onActivated: Net.cancel() }
                Btn { visible: Net.nm && Net.hasWifi && Net.wifiEnabled && Net.kind !== "wired" && !Net.busy; compact: true; icon: Theme.glyph.refresh; text: Strings.t("reconnect"); onActivated: Net.reconnect() }
                Btn { visible: Net.connected && !Net.busy; compact: true; text: Labels.t("disconnect"); onActivated: Net.disconnect() }
            }
        }
        Rectangle { visible: Net.connected; width: parent.width; height: 1; color: Theme.line }
        Facts {
            visible: Net.connected
            width: parent.width
            items: [
                [Labels.t("ip"), Net.ip], [Labels.t("gateway"), Net.gateway], ["DNS", Net.dns],
                [Labels.t("netMac"), Net.activeDevice ? Net.activeDevice.address : ""],
                [Labels.t("netSignal"), Net.kind === "wifi" ? Net.signal + "%" : ""],
                [Labels.t("netSecurity"), Net.kind === "wifi" ? (Net.details.security || (Net.activeWifi ? Net.securityLabel(Net.activeWifi.security) : "")) : ""],
                [Labels.t("netBand"), Net.details.freq ? (parseInt(Net.details.freq) >= 5900 ? "6 GHz" : parseInt(Net.details.freq) >= 4900 ? "5 GHz" : "2.4 GHz") + "  ·  " + Labels.t("netChannel") + " " + Net.details.chan : ""],
                [Labels.t("netRate"), Net.details.rate || ""],
                ["BSSID", Net.details.bssid || ""],
                [Labels.t("netSpeed"), Net.kind === "wired" && Net.wired && Net.wired.linkSpeed > 0 ? Net.wired.linkSpeed + " Mb/s" : ""],
                [Labels.t("netBackend"), Net.backend + (Net.resolved ? " + systemd-resolved" : "")]
            ]
        }
    }
    Txt { visible: Net.message !== ""; x: 4; width: parent.width - 8; text: Net.message; color: Theme.foreground; wrapMode: Text.Wrap; elide: Text.ElideNone }
    Txt { visible: !Net.available; x: 4; text: Labels.t("nmMissing"); color: Theme.grayMid }

    // ── Wi-Fi switch and scan (Registry entries, also found by the search) ──
    EntryList { page: "network"; width: parent.width; first: false }
    Txt { visible: Net.available && !Net.hasWifi; x: 4; width: parent.width - 8; text: Labels.t("netNoWifi"); color: Theme.grayMid; wrapMode: Text.Wrap; elide: Text.ElideNone }

    // ── networks in range ──
    CatHeader { visible: Net.hasWifi && Net.wifiEnabled; width: parent.width; text: Labels.t("netInRange") }
    Txt { visible: Net.hasWifi && Net.wifiEnabled && Net.networks.length === 0; x: 4; text: Net.scanning ? Strings.t("netPhaseScanning") : Strings.t("netNoNetworks"); color: Theme.grayMid }
    Repeater {
        model: Net.hasWifi && Net.wifiEnabled ? Net.networks : []
        delegate: Column {
            id: nrow
            required property var modelData
            readonly property bool connecting: modelData.busy || (Net.busy && Net.pendingSsid === modelData.ssid)
            width: root.width
            spacing: 2
            ListRow {
                width: parent.width
                icon: nrow.modelData.secure ? Theme.glyph.lock : Theme.glyph.wifi
                title: nrow.modelData.ssid
                subtitle: nrow.connecting ? Strings.t("netPhaseConnecting")
                    : [nrow.modelData.active ? Strings.t("connected") : nrow.modelData.known ? Labels.t("saved") : "",
                       nrow.modelData.obj ? Net.securityLabel(nrow.modelData.obj.security) : nrow.modelData.secure ? Strings.t("secured") : Strings.t("open")].filter(x => x).join("  ·  ")
                trailing: nrow.modelData.signal + "%"
                selected: nrow.modelData.active
                dim: nrow.connecting
                onClicked: m => {
                    if (m.button === Qt.RightButton) { if (nrow.modelData.known) Net.forget(nrow.modelData.ssid); return }
                    if (nrow.modelData.active || Net.busy) return
                    if (nrow.modelData.obj && Net.enterprise(nrow.modelData.obj.security) && !nrow.modelData.known) { Net.message = Strings.t("netEnterprise"); return }
                    if (nrow.modelData.secure && !nrow.modelData.known) root.pending = root.pending === nrow.modelData.ssid ? "" : nrow.modelData.ssid
                    else Net.connectTo(nrow.modelData.ssid, "")
                }
            }
            PasswordRow {
                visible: root.pending === nrow.modelData.ssid
                ssid: nrow.modelData.ssid
                change: nrow.modelData.known
            }
        }
    }

    // a password for a network: a new one joins it, a saved one gets a new password (Net.changePassword)
    component PasswordRow: Rectangle {
        id: prow
        property string ssid: ""
        property bool change: false
        width: root.width; height: 38
        radius: Theme.radius
        color: "transparent"; border.width: 1; border.color: pin.activeFocus ? Theme.accent : Theme.line
        onVisibleChanged: if (visible) { pin.text = ""; pin.echoMode = TextInput.Password; pin.forceActiveFocus() } else pin.text = ""
        function go() {
            if (pin.text === "") return
            if (change) Net.changePassword(ssid, pin.text); else Net.connectTo(ssid, pin.text)
            pin.text = ""; root.pending = ""
        }
        TextInput {
            id: pin
            anchors { left: parent.left; leftMargin: 12; right: eye.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            echoMode: TextInput.Password; color: Theme.white; selectionColor: Theme.grayMid
            font.family: Theme.font; font.pixelSize: Theme.fontSize
            clip: true
            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            onAccepted: prow.go()
            Keys.onEscapePressed: { text = ""; root.pending = "" }
            Txt { visible: pin.text === ""; anchors.verticalCenter: parent.verticalCenter; text: prow.change ? Labels.t("netNewPsk") : Labels.t("password"); color: Theme.grayMid; font.bold: false }
        }
        Txt {
            id: eye
            anchors { right: ok.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            text: Theme.g(pin.echoMode === TextInput.Password ? 0xf06e : 0xf070); color: Theme.grayMid
            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                        onClicked: pin.echoMode = pin.echoMode === TextInput.Password ? TextInput.Normal : TextInput.Password }
        }
        Btn { id: ok; compact: true; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
              text: prow.change ? Labels.t("netChangePsk") : Strings.t("connect"); onActivated: prow.go() }
    }

    // ── saved networks (NetworkManager profiles) ──
    CatHeader { visible: Net.nm; width: parent.width; text: Labels.t("cat_netSaved") }
    Txt { visible: Net.nm && Net.saved.length === 0; x: 4; text: Labels.t("netNoSaved"); color: Theme.grayMid }
    Repeater {
        model: Net.nm ? Net.saved : []
        delegate: ExpandRow {
            id: srow
            required property var modelData
            readonly property var inRange: Net.find(modelData.ssid)
            readonly property string work: Net.working[modelData.uuid] || ""
            width: root.width
            expanded: root.open === modelData.uuid
            selected: modelData.active
            busy: work !== ""
            icon: modelData.active ? Theme.glyph.check : Theme.glyph.wifi
            title: modelData.ssid
            subtitle: [work ? Labels.t("netWorking") : "",
                       inRange ? Labels.t("netInRangeTag") + "  " + inRange.signal + "%" : Labels.t("netOutRange"),
                       modelData.autoconnect ? Labels.t("netAutoShort") : Labels.t("netManualShort"),
                       Labels.t("netPriority") + " " + modelData.priority].filter(x => x).join("  ·  ")
            onToggled: { root.open = expanded ? "" : modelData.uuid; if (Net.pskFor !== modelData.uuid) Net.hidePsk() }

            // auto-connect
            Item {
                width: parent.width; height: 26
                Txt { anchors.verticalCenter: parent.verticalCenter; text: Labels.t("netAuto"); color: Theme.foreground; font.bold: false }
                Toggle { anchors { right: parent.right; verticalCenter: parent.verticalCenter } checked: srow.modelData.autoconnect
                         onToggled: c => Net.setAutoconnect(srow.modelData.uuid, c) }
            }
            // priority: among networks in range, the higher one is joined first
            Item {
                width: parent.width; height: 34
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Txt { text: Labels.t("netPriority"); color: Theme.foreground; font.bold: false }
                    Txt { text: Labels.t("netPriorityHelp"); color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false }
                }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Btn { compact: true; text: "−"; onActivated: Net.setPriority(srow.modelData.uuid, srow.modelData.priority - 1) }
                    Txt { width: 34; horizontalAlignment: Text.AlignHCenter; anchors.verticalCenter: parent.verticalCenter; text: srow.modelData.priority; color: Theme.white }
                    Btn { compact: true; text: "+"; onActivated: Net.setPriority(srow.modelData.uuid, srow.modelData.priority + 1) }
                }
            }
            // the stored password, only when asked for
            Item {
                width: parent.width; height: 28
                visible: srow.modelData.keyMgmt !== "" && srow.modelData.keyMgmt.indexOf("eap") < 0
                Txt {
                    anchors { left: parent.left; right: pskBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    text: Net.pskFor === srow.modelData.uuid ? Net.psk : Labels.t("password") + "  ••••••••"
                    color: Net.pskFor === srow.modelData.uuid ? Theme.white : Theme.grayMid; font.bold: false
                }
                Btn { id: pskBtn; compact: true; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                      text: Net.pskFor === srow.modelData.uuid ? Labels.t("netHidePsk") : Labels.t("netShowPsk")
                      onActivated: Net.pskFor === srow.modelData.uuid ? Net.hidePsk() : Net.showPsk(srow.modelData.uuid) }
            }
            PasswordRow { visible: root.pending === "saved:" + srow.modelData.ssid && !!srow.inRange; width: parent.width; ssid: srow.modelData.ssid; change: true }
            Flow {
                width: parent.width
                spacing: 6
                Btn { visible: !!srow.inRange && !srow.modelData.active; compact: true; text: Strings.t("connect"); onActivated: Net.connectSaved(srow.modelData.uuid) }
                Btn { visible: !!srow.inRange; compact: true; text: Labels.t("netChangePsk"); onActivated: root.pending = root.pending === "saved:" + srow.modelData.ssid ? "" : "saved:" + srow.modelData.ssid }
                Btn { compact: true; confirm: true; text: Labels.t("netForget"); onActivated: { root.open = ""; Net.forgetSaved(srow.modelData.uuid) } }
            }
        }
    }
}
