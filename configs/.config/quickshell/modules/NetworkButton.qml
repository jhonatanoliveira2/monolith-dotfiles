import QtQuick
import "../core"
import "../services"
import "../components"

// Wi-Fi: four waves showing the signal; wired / offline: the font glyph. Without internet the icon is dimmed.
// On a side bar only the icon shows, a bit larger.
// Default theme, horizontal bar: online is the icon alone; without internet the icon and the text turn white instead.
MenuButton {
    id: root
    menu: "network"
    readonly property bool refined: !Theme.nothing && !root.vertical
    readonly property bool wifi: Net.kind === "wifi"
    readonly property string icon: Net.status === "disconnected" ? Theme.glyph.offline
        : Net.status === "online" ? Theme.glyph.wired : Theme.glyph.wiredOff
    readonly property string label: Net.status === "online" ? Strings.t("online")
        : Net.status === "nointernet" ? Strings.t("nointernet") : Strings.t("disconnected")
    readonly property color tone: refined ? fade : Net.status === "online" ? BarTheme.grayLight : BarTheme.grayMid
    property color fade: Net.status === "online" ? BarTheme.grayLight : BarTheme.white
    Behavior on fade { ColorAnimation { duration: Theme.dur(200) } }
    onAlt: m => { if (m.button === Qt.MiddleButton) Net.setWifi(!Net.wifiEnabled) }

    WifiIcon { visible: root.wifi; size: root.vertical ? 18 : 15; level: Net.signalLevel; color: root.tone; dimColor: BarTheme.tint(0.16) }
    BarTxt { visible: !root.wifi; text: root.icon; color: root.tone; font.pixelSize: Theme.barIcon }
    BarTxt { visible: !root.vertical && !(root.refined && Net.status === "online"); text: root.label; color: root.tone }
}
