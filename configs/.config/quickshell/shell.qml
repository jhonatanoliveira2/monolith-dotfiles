//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "core"
import "services"
import "menus"
import "settings"
import "components"
import "capture"
import "clip"
import "polkit"

// MONOLITH shell: bar + menus + notifications. Start with `quickshell` (or `qs`).
ShellRoot {
    id: root
    // an IPC argument as a value: numbers, true / false, null; anything else stays text
    function ipcValue(v) { try { return JSON.parse(v) } catch (e) { return v } }
    Component.onCompleted: { Sys.init(); Themes.init(); MicFx.init(); AudioFx.init(); Clipboard.init() }

    // settings.json was unusable: it was copied aside before anything is written (core/Settings.qml)
    Connections {
        target: Settings
        function onCorrupted(backup) {
            Notifs.toast(Strings.t("settingsBad"), backup ? Strings.t("settingsBadCopy") + " " + backup : Strings.t("settingsBadNoCopy"))
        }
    }

    SettingsWindow {}
    // the session's polkit agent: authentication requests from any program show the shell's dialog (polkit/)
    Polkit {}
    Welcome {}

    Variants {
        model: Quickshell.screens
        delegate: Scope {
            id: scope
            required property var modelData

            Bar { id: barWin; modelData: scope.modelData }
            LazyLoader { active: Theme.barStyle === "frame"; BarFrame { screen: scope.modelData } }
            // desktop widgets (services/Widgets.qml): the desktop layer only when this monitor has some, the temporary
            // widgets' layer (above the windows) only while there are any, the editor
            // only in edit mode
            LazyLoader { active: Settings.widgetsEnabled && !Widgets.editing && Widgets.onScreen(scope.modelData.name).length > 0; WidgetLayer { modelData: scope.modelData } }
            LazyLoader { active: !Widgets.editing && Widgets.temps.length > 0; WidgetLayer { modelData: scope.modelData; tempOnly: true } }
            LazyLoader { active: Widgets.editing; WidgetLayer { modelData: scope.modelData; editing: true } }
            MenuSlot { name: "audio"; screen: scope.modelData; AudioMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "media"; screen: scope.modelData; MediaMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "network"; screen: scope.modelData; NetworkMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "bluetooth"; screen: scope.modelData; BluetoothMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "power"; screen: scope.modelData; PowerMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "brightness"; screen: scope.modelData; BrightnessMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "notifications"; screen: scope.modelData; NotificationCenter { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "calendar"; screen: scope.modelData; CalendarMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "center"; screen: scope.modelData; CenterMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "stats"; screen: scope.modelData; StatsMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "tray"; screen: scope.modelData; TrayMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "settings"; screen: scope.modelData; SettingsMenu { screen: scope.modelData; bar: barWin } }
            MenuSlot { name: "session"; screen: scope.modelData; SessionMenu { screen: scope.modelData; bar: barWin } }
            LazyLoader { active: Notifs.popups.length + Notifs.internal.length > 0; Toasts { screen: scope.modelData; monitor: scope.modelData.name } }
            OsdWindow { screen: scope.modelData }
            EdgeGlow { screen: scope.modelData }
            LazyLoader { active: Settings.centerMenu && Settings.barVertical; CenterHotZone { screen: scope.modelData } }
            // session menu (lock, suspend, reboot, power off): hover the middle of the right edge
            LazyLoader { active: Settings.sessionMenu; CenterHotZone { screen: scope.modelData; menu: "session"; edge: "right"; length: 300 } }
            // full-screen overlays, on the monitor that was focused when they opened
            OverlaySlot { name: "launcher"; screen: scope.modelData; Launcher { screen: scope.modelData } }
            OverlaySlot { name: "wallpaper"; screen: scope.modelData; WallpaperPicker { screen: scope.modelData } }
            OverlaySlot { name: "clipboard"; screen: scope.modelData; ClipboardMenu { screen: scope.modelData } }
            // screenshots and recordings (services/Capture.qml): the overlay, then the countdown / flash / card, and the
            // editor, each only while it is needed, on the monitor of the capture
            LazyLoader { active: Capture.open && Capture.screenName === scope.modelData.name; CaptureOverlay { screen: scope.modelData } }
            LazyLoader {
                active: ((Capture.cardShown || Capture.flashing) && Capture.cardScreen === scope.modelData.name)
                    || (Capture.countdown > 0 && Capture.screenName === scope.modelData.name)
                ShotCard { screen: scope.modelData }
            }
            LazyLoader { active: Capture.editing && Capture.editScreen === scope.modelData.name; ShotEditor { screen: scope.modelData } }
        }
    }

    // ── Hyprland global shortcuts (bound in hypr/modules/media-keys.lua and keybindings.lua
    //    with hl.dsp.global("quickshell:<name>")) ────────────────────────────────────────────
    component Key: GlobalShortcut { appid: "quickshell" }
    Key { name: "volumeUp"; onPressed: { Audio.nudge(5); Osd.show("volume") } }
    Key { name: "volumeDown"; onPressed: { Audio.nudge(-5); Osd.show("volume") } }
    Key { name: "volumeMute"; onPressed: { Audio.toggleMute(); Osd.show("volume") } }
    Key { name: "micMute"; onPressed: { Audio.toggleMic(); Osd.show("mic") } }
    Key { name: "brightnessUp"; onPressed: { Brightness.nudge(5); Osd.show("brightness") } }
    Key { name: "brightnessDown"; onPressed: { Brightness.nudge(-5); Osd.show("brightness") } }
    Key { name: "touchpadToggle"; onPressed: { Sys.setTouchpad(!Settings.touchpadEnabled); Osd.show("touchpad") } }
    Key { name: "kbdUp"; onPressed: { Brightness.kbdNudge(1); Osd.show("kbd") } }
    Key { name: "kbdDown"; onPressed: { Brightness.kbdNudge(-1); Osd.show("kbd") } }
    Key { name: "kbdCycle"; onPressed: { Brightness.setKbd(Brightness.kbdCurrent >= Brightness.kbdMax ? 0 : Brightness.kbdCurrent + 1); Osd.show("kbd") } }
    Key { name: "mediaToggle"; onPressed: { Media.toggle(); Osd.show("media") } }
    Key { name: "mediaNext"; onPressed: { Media.next(); Osd.show("media") } }
    Key { name: "mediaPrev"; onPressed: { Media.previous(); Osd.show("media") } }
    Key { name: "notifications"; onPressed: Popups.toggleFocused("notifications") }
    Key { name: "launcher"; onPressed: Popups.toggleOverlay("launcher") }
    Key { name: "wallpaper"; onPressed: Popups.toggleOverlay("wallpaper") }
    Key { name: "clipboard"; onPressed: Clipboard.open() }
    Key { name: "media"; onPressed: Popups.toggleFocused("media") }
    Key { name: "session"; onPressed: Popups.toggleFocused("settings") }
    Key { name: "widgets"; onPressed: Widgets.edit(!Widgets.editing) }
    Key { name: "settingsApp"; onPressed: Popups.appOpen ? Popups.closeApp() : Popups.openApp("system") }
    // capture: the overlay in region mode; the bindings open it in the mode they stand for (record again = stop)
    Key { name: "capture"; onPressed: Capture.start("region") }
    Key { name: "captureArea"; onPressed: Capture.start("region") }
    Key { name: "captureScreen"; onPressed: Capture.start("screen") }
    Key { name: "captureRecord"; onPressed: Capture.start("record") }

    // Key bindings:  qs ipc call shell toggle settings   |   qs ipc call shell close   |   qs ipc call shell welcome
    IpcHandler {
        target: "shell"
        function toggle(name: string): void { Popups.toggleFocused(name) }
        function close(): void { Popups.close() }
        function launcher(): void { Popups.toggleOverlay("launcher") }
        function wallpaper(): void { Popups.toggleOverlay("wallpaper") }
        function bar(position: string): void { if (["top", "bottom", "left", "right"].indexOf(position) >= 0) Settings.barPosition = position }
        function settings(page: string): void { Popups.openApp(page) }
        function welcome(): void { Popups.openWelcome() }
        function dnd(): void { Settings.dnd = !Settings.dnd }
        function reload(): void { Quickshell.reload(true) }
    }

    // Desktop widgets:  qs ipc call widgets edit   |   qs ipc call widgets add clock   |   qs ipc call widgets temp lyrics
    IpcHandler {
        target: "widgets"
        function edit(): void { Widgets.edit(!Widgets.editing) }
        function add(type: string): void { Widgets.add(type, Popups.focusedScreen()) }
        function temp(type: string): void { Widgets.addTemp(type) }
        // the placed widgets (JSON) and changes to one of them by uid (also used by tests/smoke-shell.sh):
        //   qs ipc call widgets size <uid> 480 160   |   set <uid> style outline   |   option <uid> seconds false
        function list(): string { return JSON.stringify(Widgets.list.concat(Widgets.temps)) }
        function size(uid: string, w: int, h: int): void { Widgets.setSize(uid, w, h) }
        function set(uid: string, key: string, value: string): void { Widgets.set(uid, key, root.ipcValue(value)) }
        function option(uid: string, id: string, value: string): void { Widgets.setOption(uid, id, root.ipcValue(value)) }
    }

    // Colour theme:  qs ipc call theme set dynamic   |   qs ipc call theme preset nord   |   qs ipc call theme regenerate
    IpcHandler {
        target: "theme"
        function set(mode: string): void { if (["default", "dynamic", "preset"].indexOf(mode) >= 0) Themes.setMode(mode) }
        function preset(id: string): void { if (Palettes.preset(id)) Themes.setMode("preset", id) }
        function regenerate(): void { Settings.themeMode = "dynamic"; Themes.regenerate() }
        function status(): string {
            const p = Settings.themePalette
            return [Settings.themeMode, Themes.status, Themes.error, Theme.background, Theme.foreground, Theme.accent,
                    p ? p.source : "", p ? p.outputs : ""].join("\t")
        }
    }

    // Microphone noise suppression:  qs ipc call micnoise toggle   |   qs ipc call micnoise engine deepfilter   |
    // qs ipc call micnoise status (engine, on, running, chain active, the installed engines)
    IpcHandler {
        target: "micnoise"
        function toggle(): void { Settings.micNoise = !Settings.micNoise; MicFx.schedule() }
        function set(on: bool): void { if (Settings.micNoise !== on) { Settings.micNoise = on; MicFx.schedule() } }
        function engine(id: string): string { MicFx.setEngine(id); return MicFx.engine + (MicFx.installed(id) ? "" : " (" + id + " is not installed)") }
        // qs ipc call micnoise param rnnoise vad 60   (keys: MicFx.engines[].params)
        function param(id: string, key: string, value: string): string {
            const e = MicFx.engineInfo(id), p = e ? e.params.find(q => q.key === key) : null
            if (!p) return "unknown: " + id + "." + key
            MicFx.setParam(id, key, p.type === "choice" ? value : Number(value))
            return id + "." + key + " = " + MicFx.param(id, key)
        }
        function status(): string {
            return [MicFx.engine, Settings.micNoise ? "on" : "off", MicFx.noise ? "running" : "idle", MicFx.active ? "active" : "inactive",
                    MicFx.engines.filter(e => MicFx.installed(e.id)).map(e => e.id).join(",")].join("\t")
        }
    }

    IpcHandler {
        target: "media"
        function toggle(): void { Media.toggle() }
        function next(): void { Media.next() }
        function previous(): void { Media.previous() }
        function seek(seconds: real): void { Media.seekBy(seconds) }
        function search(query: string): void { Media.searchProvider(query) }
    }

    // A screenshot taken outside the overlay: `qs ipc call screenshot notify <file>` shows the capture card
    IpcHandler {
        target: "screenshot"
        function notify(path: string): void { Capture.showCard(path, "image", "", null, false) }
    }

    // Screenshots and recordings:  qs ipc call capture open region|window|screen|record   |   qs ipc call capture stop   |
    // qs ipc call capture edit <png> (the editor on any picture)
    // qs ipc call capture status  (recording | idle, the recording's file, the last screenshot)
    IpcHandler {
        target: "capture"
        function open(mode: string): void { Capture.start(["region", "window", "screen", "record"].indexOf(mode) >= 0 ? mode : "region") }
        function record(): void { Capture.start("record") }
        function stop(): void { if (Capture.recording) Capture.stopRecording() }
        function edit(path: string): void { if (path !== "") Capture.openEditor(path) }
        function status(): string { return [Capture.recording ? "recording" : "idle", Capture.recFile, Capture.lastPath].join("\t") }
    }

    // Clipboard history (clip/ClipboardMenu.qml):  qs ipc call clipboard toggle   |   qs ipc call clipboard count
    IpcHandler {
        target: "clipboard"
        function toggle(): void { Clipboard.open() }
        function count(): int { return Clipboard.count }
    }

    // Notifications kept in the history: `qs ipc call notifs count` (the lock screen, lock.qml, shows it)
    IpcHandler {
        id: notifsIpc
        target: "notifs"
        function count(): int { return Notifs.count }
        // the lock screen of the default theme (lock/NotifList.qml) reads the list, listens to
        // `changed` (qs ipc listen notifs changed) and clears it
        signal changed(count: int)
        function list(): string { return Notifs.snapshot() }
        function clear(): void { Notifs.clearAll() }
    }
    Connections { target: Notifs; function onChanged() { notifsIpc.changed(Notifs.count) } }
}
