pragma Singleton
import QtQuick
import Quickshell

// Defaults live in Settings.qml (editable from the Settings app); the commands below are edited by hand.
Singleton {
    property string language: Settings.language
    property bool animations: Settings.shellAnimations
    property bool builtinNotifications: Settings.builtinNotifications
    property bool showPlayer: Settings.showPlayer
    property bool showSysmon: Settings.showSysmon
    // player title width in characters: grows with the text between these bounds (max is never below min)
    property int titleMin: Math.max(6, Math.min(40, Settings.titleMin))
    property int titleMax: Math.max(titleMin, Math.min(80, Settings.titleMax))
    property int volumeStep: Settings.volumeStep
    property real animationScale: Settings.animationScale
    // Settings > Bar > "No transparency" makes every surface of the shell opaque
    property real barOpacity: Settings.opaque ? 1 : Settings.barOpacity
    property real menuOpacity: Settings.opaque ? 1 : Settings.menuOpacity
    // (the Nothing theme has its own widget opacity, 70 % by default: Nothing.widgetOpacity)
    property real widgetOpacity: Settings.opaque ? 1 : Nothing.active ? Nothing.widgetOpacity : Settings.widgetOpacity
    property string settingsMode: Settings.settingsMode   // "window" | "overlay"
    property int toastTimeout: Settings.toastTimeout   // ms (critical notifications stay until dismissed, see Settings.criticalSticky)

    // terminal for everything the shell opens in one (Settings > Launcher)
    readonly property string terminal: String(Settings.launcherTerminal || "").trim() || "ghostty"

    // Commands used by the settings menu
    // the MONOLITH lock screen (lock.qml) through its launcher, which falls back to hyprlock (hypr/scripts/lock.sh)
    // suspend / hibernate, only once the session is locked: sleepCommand.concat(["suspend"])
    property var sleepCommand: ["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/sleep.sh"]
    property var lockCommand: [Quickshell.env("HOME") + "/.config/hypr/scripts/lock.sh"]
    // by full path: the session PATH Quickshell inherits from Hyprland usually lacks ~/.local/bin
    readonly property string wallpaperMenu: Quickshell.env("HOME") + "/.local/bin/wallpaper-menu"
    property var wallpaperCommand: [wallpaperMenu]
    property var logoutCommand: ["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && exec hyprshutdown || exec hyprctl dispatch 'hl.dsp.exit()'"]
    property var hyprEval: ["hyprctl", "eval"]   // runtime option changes go through the Lua API (hl.config)
}
