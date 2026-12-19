import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"

// Opens the Settings app. "window": a real floating window (add a Hyprland float rule for the title
// "Monolith Settings"); its size comes from the monitor in focus when it opens (72 % x 80 % of it, never
// below 1000 x 660 nor above 1500 x 940, and always 80 px inside the screen), fixed while it stays open.
// "overlay": a layer-shell surface over everything (never tiled).
Scope {
    id: root
    property size openSize: Qt.size(1000, 660)
    property bool windowOpen: false
    function fit() {
        const mon = Hyprland.focusedMonitor
        const scr = mon ? Quickshell.screens.find(s => s.name === mon.name) : null
        const sw = scr ? scr.width : 1920, sh = scr ? scr.height : 1080
        const clamp = (v, lo, hi, room) => Math.round(Math.max(Math.min(lo, room), Math.min(v, hi, room)))
        return Qt.size(clamp(sw * 0.72, 1000, 1500, sw - 80), clamp(sh * 0.8, 660, 940, sh - 80))
    }
    // the size is taken before the window exists, so it opens at it (and moving focus does not resize it)
    function sync() {
        const want = Popups.appOpen && Config.settingsMode === "window"
        if (want && !windowOpen) openSize = fit()
        windowOpen = want
    }
    Component.onCompleted: sync()
    Connections { target: Popups; function onAppOpenChanged() { root.sync() } }
    Connections { target: Config; function onSettingsModeChanged() { root.sync() } }

    LazyLoader {
        active: root.windowOpen
        FloatingWindow {
            title: "Monolith Settings"
            implicitWidth: root.openSize.width
            implicitHeight: root.openSize.height
            color: "transparent"
            visible: true
            onVisibleChanged: if (!visible) Popups.closeApp()
            SettingsApp { anchors.fill: parent }
        }
    }
    LazyLoader {
        active: Popups.appOpen && Config.settingsMode === "overlay"
        PanelWindow {
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: Qt.rgba(0, 0, 0, 0.45)
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            MouseArea { anchors.fill: parent; onClicked: Popups.closeApp() }
            SettingsApp { width: Math.min(1000, parent.width - 80); height: Math.min(660, parent.height - 80); anchors.centerIn: parent }
        }
    }
}
