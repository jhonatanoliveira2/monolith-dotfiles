import QtQuick
import "../core"
import "../services"
import "../components"

// Settings > Bluetooth: the full management the bar's menu leaves out. The adapter (on / off, visible to
// other devices, scan), automatic reconnection (the monolith-bt-reconnect user service), and every device
// with its details (address, type, state, battery) and its own actions: pair, connect, disconnect, trust,
// remove. Everything goes through services/Bt.qml (BlueZ over D-Bus); pairing prompts open the bar menu.
Column {
    id: root
    spacing: 8
    property string open: ""             // address of the device whose options are shown

    readonly property var known: Bt.enabled ? Bt.devices.filter(d => d.paired || d.trusted) : []
    readonly property var found: Bt.enabled ? Bt.devices.filter(d => !d.paired && !d.trusted) : []

    Component.onCompleted: Bt.readReconnect()
    Component.onDestruction: if (Bt.discovering) Bt.scan(false)

    // a switch with a title and a line of help (adapter visibility, automatic reconnection)
    component Option: Item {
        id: opt
        property string title: ""
        property string help: ""
        property bool checked: false
        property bool allowed: true
        signal toggled(bool on)
        width: parent ? parent.width : 0
        height: Math.max(34, txt.implicitHeight)
        opacity: allowed ? 1 : 0.5
        Column {
            id: txt
            anchors { left: parent.left; right: sw.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 2
            Txt { width: parent.width; text: opt.title; color: Theme.foreground; font.bold: false }
            Txt { width: parent.width; visible: text !== ""; text: opt.help; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false
                  wrapMode: Text.Wrap; elide: Text.ElideNone }
        }
        Toggle { id: sw; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                 checked: opt.checked; interactive: opt.allowed; onToggled: c => opt.toggled(c) }
    }

    // ── adapter ──
    CatHeader { width: parent.width; first: true; text: Labels.t("cat_btAdapter") }
    EntryList { page: "bluetooth"; width: parent.width; first: false }
    Txt { visible: !Bt.present; x: 4; width: parent.width - 8; text: Labels.t("noAdapter"); color: Theme.grayMid; wrapMode: Text.Wrap; elide: Text.ElideNone }
    Txt { visible: Bt.present && !Bt.enabled; x: 4; width: parent.width - 8; text: Bt.blocked ? Strings.t("btBlocked") : Labels.t("adapterOff"); color: Theme.grayMid; wrapMode: Text.Wrap; elide: Text.ElideNone }
    Panel {
        visible: Bt.enabled
        width: root.width
        Item {
            width: parent.width; height: 40
            Txt { id: aic; anchors.verticalCenter: parent.verticalCenter; width: 26; text: Bt.anyConnected ? Theme.glyph.btConn : Theme.glyph.btOn; color: Theme.foreground; font.pixelSize: 20 }
            Column {
                anchors { left: aic.right; leftMargin: 12; right: scanBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                Txt { width: parent.width; color: Theme.white; font.pixelSize: 15; text: Bt.present ? String(Bt.adapter.name || Bt.adapter.adapterId || "Bluetooth") : "" }
                Txt { width: parent.width; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false
                      text: Bt.discovering ? Strings.t("btScanning") : Labels.t("btKnownCount").replace("%1", root.known.length) }
            }
            Btn {
                id: scanBtn
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                compact: true; icon: Theme.glyph.refresh
                text: Bt.discovering ? Labels.t("stopScan") : Labels.t("scan")
                active: Bt.discovering
                onActivated: Bt.scan(!Bt.discovering)
            }
        }
        Rectangle { width: parent.width; height: 1; color: Nothing.active ? Nothing.line : Theme.line }
        Option {
            title: Labels.t("btDiscoverable")
            help: Labels.t("btDiscoverableHelp")
            checked: Bt.present && Bt.adapter.discoverable
            onToggled: on => Bt.setDiscoverable(on)
        }
        Option {
            title: Labels.t("btAutoReconnect")
            help: Bt.reconnectState === "missing" ? Labels.t("btRcMissing")
                : Bt.reconnectBusy ? Labels.t("netWorking")
                : Labels.t("btAutoReconnectHelp") + "  ·  " + (Bt.reconnectState === "active" ? Labels.t("btRcActive") : Labels.t("btRcOff"))
            checked: Bt.reconnectState === "active"
            allowed: Bt.reconnectState !== "missing" && Bt.reconnectState !== "" && !Bt.reconnectBusy
            onToggled: on => Bt.setAutoReconnect(on)
        }
    }
    Txt { visible: Bt.message !== ""; x: 4; width: parent.width - 8; text: Bt.message; color: Theme.foreground; wrapMode: Text.Wrap; elide: Text.ElideNone }

    // a device: header (type, name, state) that opens on its details and actions
    component Device: ExpandRow {
        id: dev
        required property var modelData
        readonly property var d: modelData
        readonly property bool working: Bt.busy(d)
        width: root.width
        expanded: root.open === String(d.address)
        selected: d.connected
        busy: working
        icon: Bt.glyph(d)
        title: Bt.label(d)
        subtitle: [Strings.t(Bt.kind(d).key), Bt.status(d), d.trusted && !d.connected ? Labels.t("btTrustedTag") : ""].filter(x => x).join("  ·  ")
        onToggled: root.open = expanded ? "" : String(d.address)

        Facts {
            width: parent.width
            items: [
                [Labels.t("btAddress"), dev.d.address],
                [Labels.t("btType"), Strings.t(Bt.kind(dev.d).key)],
                [Labels.t("btState"), Bt.status(dev.d)],
                [Labels.t("btBattery"), dev.d.batteryAvailable ? Math.round(dev.d.battery * 100) + "%" : ""],
                [Labels.t("btPairedLabel"), dev.d.paired ? (dev.d.bonded ? Labels.t("btBonded") : Labels.t("yes")) : Labels.t("no")]
            ]
        }
        Option {
            title: Labels.t("btTrusted")
            help: Labels.t("btTrustedHelp")
            checked: dev.d.trusted
            allowed: !dev.working
            onToggled: on => Bt.setTrusted(dev.d, on)
        }
        Flow {
            width: parent.width
            spacing: 6
            Btn { visible: !dev.d.paired && !dev.d.pairing; compact: true; text: Labels.t("btPair"); onActivated: Bt.pair(dev.d) }
            Btn { visible: dev.d.pairing; compact: true; text: Strings.t("cancel"); onActivated: dev.d.cancelPair() }
            Btn { visible: dev.d.paired && !dev.d.connected && !dev.working; compact: true; text: Strings.t("connect"); onActivated: Bt.connect(dev.d) }
            Btn { visible: dev.d.connected && !dev.working; compact: true; text: Strings.t("disconnect"); onActivated: Bt.disconnect(dev.d) }
            Btn { visible: (dev.d.paired || dev.d.trusted) && !dev.working; compact: true; confirm: true; icon: Theme.glyph.trash; text: Labels.t("btRemove")
                  onActivated: { root.open = ""; Bt.forget(dev.d) } }
        }
    }

    // ── paired devices ──
    CatHeader { visible: Bt.enabled; width: parent.width; text: Labels.t("cat_btPaired") }
    Txt { visible: Bt.enabled && root.known.length === 0; x: 4; text: Labels.t("btNoPaired"); color: Theme.grayMid }
    Repeater { model: root.known; delegate: Device {} }

    // ── found by the scan ──
    CatHeader { visible: Bt.enabled; width: parent.width; text: Labels.t("cat_btFound") }
    Txt { visible: Bt.enabled && root.found.length === 0; x: 4; width: parent.width - 8; wrapMode: Text.Wrap; elide: Text.ElideNone
          text: Bt.discovering ? Strings.t("btScanning") : Labels.t("btScanHint"); color: Theme.grayMid }
    Repeater { model: root.found; delegate: Device {} }
}
