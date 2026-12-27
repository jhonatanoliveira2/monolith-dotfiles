pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Preferences saved in ~/.local/state/quickshell-monolith/settings.json.
// Hyprland values use -1 = "not touched from the menu" (your hyprland.lua stays in charge).
Singleton {
    id: root
    property alias dnd: adapter.dnd
    property alias keepAwake: adapter.keepAwake
    property alias gapsIn: adapter.gapsIn
    property alias gapsOut: adapter.gapsOut
    property alias borderSize: adapter.borderSize
    property alias rounding: adapter.rounding
    property alias animations: adapter.animations
    property alias blur: adapter.blur
    property alias shadow: adapter.shadow
    // shell preferences (Settings app)
    property alias language: adapter.language
    property alias shellAnimations: adapter.shellAnimations
    property alias animationScale: adapter.animationScale
    property alias barOpacity: adapter.barOpacity
    property alias menuOpacity: adapter.menuOpacity
    property alias builtinNotifications: adapter.builtinNotifications
    property alias showPlayer: adapter.showPlayer
    property alias showEqualizer: adapter.showEqualizer
    property alias showSysmon: adapter.showSysmon
    property alias showWindowTitle: adapter.showWindowTitle
    property alias hoverMenus: adapter.hoverMenus
    property alias osd: adapter.osd
    property alias persistentWorkspaces: adapter.persistentWorkspaces
    property alias titleMin: adapter.titleMin
    property alias titleMax: adapter.titleMax
    property alias volumeStep: adapter.volumeStep
    property alias settingsMode: adapter.settingsMode
    property alias repoPath: adapter.repoPath
    property alias toastTimeout: adapter.toastTimeout
    property alias maxToasts: adapter.maxToasts
    property alias notifHistoryMax: adapter.notifHistoryMax
    property alias criticalSticky: adapter.criticalSticky
    property alias ytmPort: adapter.ytmPort
    property alias ytmToken: adapter.ytmToken
    property alias batteryAlerts: adapter.batteryAlerts
    property alias criticalAction: adapter.criticalAction
    property alias autoProfile: adapter.autoProfile
    property alias batterySaver: adapter.batterySaver
    property alias touchpadEnabled: adapter.touchpadEnabled
    property alias quickSections: adapter.quickSections
    property alias quickToggles: adapter.quickToggles
    property alias quickShortcuts: adapter.quickShortcuts
    property alias quickSession: adapter.quickSession
    property alias clock24: adapter.clock24
    property alias clockSeconds: adapter.clockSeconds
    property alias clockDate: adapter.clockDate
    property alias clockSep: adapter.clockSep
    property alias clockCustom: adapter.clockCustom
    property alias profileName: adapter.profileName
    property alias profileSubtitle: adapter.profileSubtitle
    property alias profileAvatar: adapter.profileAvatar
    property alias profileInMenu: adapter.profileInMenu
    property alias profileOnLock: adapter.profileOnLock
    property alias lockMedia: adapter.lockMedia            // the music on the lock screen (default theme)
    property alias lockNotifs: adapter.lockNotifs          // the text of the notifications there (default theme); off = only how many
    property alias lockScreen: adapter.lockScreen          // "monolith" (lock.qml) | "hyprlock" (read by hypr/scripts/lock.sh)
    property alias profileAsLogo: adapter.profileAsLogo
    // screenshots and recordings (services/Capture.qml, Settings > Capture); "" folders = the XDG pictures / videos folder
    property alias captureDir: adapter.captureDir
    property alias captureName: adapter.captureName
    property alias captureCopy: adapter.captureCopy
    property alias captureSound: adapter.captureSound
    property alias captureFreeze: adapter.captureFreeze
    property alias captureCard: adapter.captureCard
    property alias captureSort: adapter.captureSort
    property alias captureSortBy: adapter.captureSortBy
    property alias captureSortKind: adapter.captureSortKind
    property alias recordDir: adapter.recordDir
    property alias recordAudio: adapter.recordAudio
    property alias recordFps: adapter.recordFps
    property alias recordQuality: adapter.recordQuality
    property alias recordCursor: adapter.recordCursor
    property alias recordCodec: adapter.recordCodec
    // clipboard history (services/Clipboard.qml, hypr/scripts/clipboard.sh reads the clip* keys too; Settings > Clipboard)
    property alias clipHistory: adapter.clipHistory
    property alias clipMax: adapter.clipMax
    property alias clipPaste: adapter.clipPaste
    property alias clipSensitive: adapter.clipSensitive
    property alias clipIgnore: adapter.clipIgnore
    property alias barPosition: adapter.barPosition
    property alias barModules: adapter.barModules
    property alias barGapStart: adapter.barGapStart
    property alias barGapCenter: adapter.barGapCenter
    property alias barGapEnd: adapter.barGapEnd
    property alias menuStyle: adapter.menuStyle
    property alias barStyle: adapter.barStyle
    property alias frameTone: adapter.frameTone
    property alias barShadow: adapter.barShadow
    property alias barShadowStrength: adapter.barShadowStrength
    property alias centerMenu: adapter.centerMenu
    property alias sessionMenu: adapter.sessionMenu
    property alias centerTab: adapter.centerTab
    property alias centerHistory: adapter.centerHistory
    property alias centerHistoryKeep: adapter.centerHistoryKeep
    property alias weatherByIp: adapter.weatherByIp
    property alias lyricsLrclib: adapter.lyricsLrclib
    property alias lyricsNetease: adapter.lyricsNetease
    property alias lyricsOvh: adapter.lyricsOvh
    property var centerSession: []       // the history of this session only, used while centerHistoryKeep is off (never saved)
    property alias widgets: adapter.widgets
    property alias widgetsEnabled: adapter.widgetsEnabled
    property alias widgetsAutoHide: adapter.widgetsAutoHide
    property alias widgetOpacity: adapter.widgetOpacity
    property alias weatherLocation: adapter.weatherLocation
    property alias shellBlur: adapter.shellBlur
    property alias opaque: adapter.opaque
    property alias launcherIcons: adapter.launcherIcons
    property alias launcherComments: adapter.launcherComments
    property alias launcherSort: adapter.launcherSort
    property alias launcherMax: adapter.launcherMax
    property alias launcherUsage: adapter.launcherUsage
    property alias launcherCalc: adapter.launcherCalc
    property alias launcherCommands: adapter.launcherCommands
    property alias launcherTerminal: adapter.launcherTerminal
    property alias wpStaticDir: adapter.wpStaticDir
    property alias wpLiveDir: adapter.wpLiveDir
    property alias wpTransition: adapter.wpTransition
    property alias wpDuration: adapter.wpDuration
    property alias wpLiveAudio: adapter.wpLiveAudio
    property alias wpLivePause: adapter.wpLivePause
    property alias wpColumns: adapter.wpColumns
    property alias wpOrder: adapter.wpOrder
    property alias themeMode: adapter.themeMode
    property alias themePreset: adapter.themePreset
    property alias themePalette: adapter.themePalette
    property alias themeFollow: adapter.themeFollow
    property alias nothing: adapter.nothing
    property alias nothingLookDone: adapter.nothingLookDone
    property alias themeVscode: adapter.themeVscode
    property alias micNoise: adapter.micNoise
    property alias micNoiseLevel: adapter.micNoiseLevel
    property alias micNoiseEngine: adapter.micNoiseEngine
    property alias micNoiseParams: adapter.micNoiseParams
    property alias micEq: adapter.micEq
    property alias micEqGains: adapter.micEqGains
    property alias micFxSource: adapter.micFxSource
    property alias audioFx: adapter.audioFx
    property alias audioEqGains: adapter.audioEqGains
    property alias audioBass: adapter.audioBass
    property alias audioBoost: adapter.audioBoost
    property alias audioVirt: adapter.audioVirt
    property alias audioSpin: adapter.audioSpin
    property alias audioSpinSpeed: adapter.audioSpinSpeed
    property alias audioFxTarget: adapter.audioFxTarget
    property alias welcomeDone: adapter.welcomeDone   // first-run welcome seen (menus/Welcome.qml)
    property alias wpDefaultDone: adapter.wpDefaultDone   // first-run default wallpaper handled (services/Wallpapers.qml)
    property alias overrides: adapter.overrides     // other Hyprland options, by Sys key: { "kbLayout": "us" }

    readonly property bool barVertical: barPosition === "left" || barPosition === "right"
    // pattern of the bar clock (Qt.formatDateTime)
    readonly property string clockPattern: clockCustom.trim() !== "" ? clockCustom
        : (clock24 ? "HH:mm" : "h:mm") + (clockSeconds ? ":ss" : "") + (clock24 ? "" : " AP") + (clockDate ? clockSep + clockDate : "")
    readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/quickshell-monolith"
    property bool ready: false
    property bool loaded: false          // true once settings.json was read (or created)
    // The lock screen (lock.qml, a process of its own) reads the preferences but never writes them: the shell's
    // process owns settings.json, and two writers would undo each other's changes. Set by hypr/scripts/lock.sh.
    readonly property bool readOnly: Quickshell.env("MONOLITH_SETTINGS_READONLY") === "1"
    signal loadedOnce()

    function markLoaded() { if (!loaded) { loaded = true; loadedOnce() } }

    Process {
        command: ["mkdir", "-p", root.dir]
        running: true
        onExited: root.ready = true
    }

    // Writes are batched (several changes in a row become one write) and the change notification caused by
    // our own write is ignored: reloading it would bring back a half-written state and drop later changes.
    // Edits made to the file by hand are still picked up.
    //
    // A settings.json that cannot be used (not a JSON object, or unreadable) is never overwritten as it is: the
    // adapter would otherwise keep its defaults and the next change would replace every preference with them.
    // It is first copied to settings.json.bad-<date> (`writeBlocked` holds the writes until the copy exists;
    // if the copy fails, or the file cannot be read at all, nothing is written in this session) and `corrupted`
    // tells the shell, which shows a toast (shell.qml).
    property double lastWrite: 0
    property bool writeBlocked: false
    property string loadError: ""        // why settings.json was not used ("" = fine)
    property string corruptBackup: ""    // where the unusable file was copied
    signal corrupted(string backup)

    // "" when the text is a JSON object, else the reason
    function jsonProblem(text) {
        try {
            const v = JSON.parse(text)
            return v !== null && typeof v === "object" && !Array.isArray(v) ? "" : "not a JSON object"
        } catch (e) { return String(e) }
    }
    function quarantine(why) {
        if (readOnly) { loadError = why; writeBlocked = true; return }
        if (backupProc.running) return
        loadError = why
        writeBlocked = true
        writeSoon.stop()
        const dst = file.path + ".bad-" + Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss")
        console.warn("[settings] settings.json is not usable (" + why + "): keeping a copy in", dst)
        backupProc.dst = dst
        backupProc.command = ["cp", "-p", "--", file.path, dst]
        backupProc.running = true
    }
    Process {
        id: backupProc
        property string dst: ""
        stderr: StdioCollector { id: backupErr }
        onExited: code => {
            if (code !== 0) {
                console.warn("[settings] the copy failed (" + backupErr.text.trim() + "): settings.json is left untouched, changes are not saved")
                root.corrupted("")
                return
            }
            root.corruptBackup = dst
            root.writeBlocked = false
            root.corrupted(dst)
            writeSoon.restart()          // defaults + whatever was changed meanwhile
        }
    }
    Timer { id: writeSoon; interval: 80; onTriggered: { if (root.writeBlocked || root.readOnly) return; root.lastWrite = Date.now(); file.writeAdapter() } }
    FileView {
        id: file
        path: root.ready ? root.dir + "/settings.json" : ""
        watchChanges: true
        onFileChanged: if (!writeSoon.running && Date.now() - root.lastWrite > 1000) reload()
        onLoaded: {
            const t = text()
            const why = root.jsonProblem(t)
            if (String(t).trim() === "") { if (!root.readOnly) writeAdapter() }   // nothing to lose: the defaults go in
            else if (why) root.quarantine(why)
            else if (!backupProc.running) { root.loadError = ""; root.writeBlocked = false }
            root.markLoaded()
        }
        onAdapterUpdated: if (!root.writeBlocked) writeSoon.restart()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) { if (!root.readOnly) writeAdapter() }
            else {
                // exists but cannot be read (permissions, I/O): writing over it would lose it
                root.loadError = FileViewError.toString(error)
                root.writeBlocked = true
                console.warn("[settings] settings.json could not be read (" + root.loadError + "): changes are not saved in this session")
            }
            root.markLoaded()
        }
        adapter: JsonAdapter {
            id: adapter
            property bool dnd: false
            property bool keepAwake: false
            property int gapsIn: -1
            property int gapsOut: -1
            property int borderSize: -1
            property int rounding: -1
            property int animations: -1
            property int blur: -1
            property int shadow: -1
            property string language: "pt"
            property bool shellAnimations: true
            property real animationScale: 1.0
            property real barOpacity: 0.5
            property real menuOpacity: 0.86
            property bool builtinNotifications: true
            property bool showPlayer: true
            property bool showEqualizer: true
            property bool showSysmon: true
            property bool showWindowTitle: false
            property bool hoverMenus: true
            property bool osd: true
            property int persistentWorkspaces: 0
            property int titleMin: 13
            property int titleMax: 30
            property int volumeStep: 2
            property string settingsMode: "window"
            property string repoPath: ""
            property int toastTimeout: 6000        // ms
            property int maxToasts: 4
            property int notifHistoryMax: 100      // notifications kept in the history (the oldest are dropped)
            property bool criticalSticky: true
            property int ytmPort: 26538            // th-ch/youtube-music "API Server" plugin
            property string ytmToken: ""
            property bool batteryAlerts: true      // toasts at 20 / 10 / 5 %
            property string criticalAction: "none" // at 5 %: none | suspend | hibernate | poweroff
            property string autoProfile: "off"     // off | balanced | performance (profile on AC; saver on battery)
            property bool batterySaver: false      // blur, shadows and animations off on battery
            property bool touchpadEnabled: true
            // quick menu (Arch button): sections in order, quick switches, shortcuts and session buttons (services/QuickMenu.qml)
            property var quickSections: []        // [{ id, on }] — empty = defaults
            property var quickToggles: ["wifi", "dnd", "keepAwake"]               // = QuickMenu.defaultToggles
            property var quickShortcuts: null     // [{ k: "builtin" | "app" | "page", v, l }] — null = defaults
            property var quickSession: ["logout", "reboot", "poweroff", "suspend", "hibernate"]   // = QuickMenu.defaultSession
            // bar clock: clockCustom (Qt date format) wins over the presets
            property bool clock24: true
            property bool clockSeconds: false
            property string clockDate: "dd/MM/yy"  // "" = no date
            property string clockSep: " ~ "
            property string clockCustom: ""
            // profile (services/Profile.qml)
            property string profileName: ""        // "" = real name from passwd, else the user name
            property string profileSubtitle: ""    // "" = user@host
            property string profileAvatar: ""      // copy kept in the state dir
            property bool profileInMenu: true
            property bool profileOnLock: true
            property bool lockMedia: true
            property bool lockNotifs: true
            property string lockScreen: "monolith"
            property bool profileAsLogo: false
            property string captureDir: ""                    // "" = ~/Pictures/Screenshots
            property string captureName: "%Y-%m-%d_%H-%M-%S"  // capture/shot.js fileName()
            property bool captureCopy: true
            property bool captureSound: false
            property bool captureFreeze: true
            property int captureCard: 5                       // seconds the preview card stays
            // ~/.local/bin/monolith-shots: a subfolder per game / app, decided before the file is written
            property bool captureSort: true
            property string captureSortBy: "games"            // games (and fullscreen apps) | apps (every app)
            property bool captureSortKind: false              // <folder>/<region|window|screen>/
            property string recordDir: ""                     // "" = XDG videos folder
            property string recordAudio: "output"             // none | output | mic | both
            property int recordFps: 60
            property string recordQuality: "ultra"            // medium | high | very_high | ultra
            property bool recordCursor: true
            property string recordCodec: "hevc"               // auto | h264 | hevc | av1
            property bool clipHistory: true                   // false: copies are not stored (pause)
            property int clipMax: 500                         // cliphist -max-items (pins are kept apart)
            property bool clipPaste: true                     // Enter pastes into the window (Hyprland send_shortcut)
            property bool clipSensitive: true                 // skip password-manager copies (x-kde-passwordManagerHint)
            property string clipIgnore: "org.keepassxc.KeePassXC,Bitwarden,1Password"   // window classes never stored
            // bar: edge of the screen and the modules of each zone (services/BarLayout.qml)
            property string barPosition: "top"     // top | bottom | left | right
            property var barModules: null          // { start: [ids], center: [ids], end: [ids] } — null = defaults
            property int barGapStart: 5            // px between the modules of each zone
            property int barGapCenter: 2
            property int barGapEnd: 2
            property var widgets: []               // desktop widgets: [{ uid, type, screen, x, y }] (services/Widgets.qml)
            property bool widgetsEnabled: true
            property bool widgetsAutoHide: false   // hide the widgets while the monitor's workspace has windows
            property real widgetOpacity: 0.6       // widget card background, 0 (transparent) .. 1
            property bool centerMenu: true         // menus/CenterMenu.qml, opened by hovering the middle of the bar
            property bool sessionMenu: true        // menus/SessionMenu.qml, opened by hovering the middle of the right edge
            property int centerTab: 0              // its last open tab
            property var centerHistory: []         // its command line history (latest last)
            property bool centerHistoryKeep: true  // off: the history lives in memory only (commands may hold secrets)
            property string weatherLocation: ""    // place geocoded by Open-Meteo ("" = located by IP, scripts/weather.sh)
            // what leaves the machine (docs: "Network requests made by the shell")
            property bool weatherByIp: true        // no city set: ask ipinfo.io where this IP is (off: no weather until a city is set)
            property bool lyricsLrclib: true       // lyrics sources: artist / title / album are sent to each enabled one
            property bool lyricsNetease: true      // music.163.com
            property bool lyricsOvh: true          // lyrics.ovh
            property string barStyle: "capsule"    // flat | capsule | frame (core/Theme.qml)
            property int frameTone: 14             // frame style: 0 = black .. 100 = the theme tint (core/Theme.qml)
            property bool barShadow: true          // capsule / frame styles
            property int barShadowStrength: 80     // %
            property string menuStyle: "auto"      // auto (attached on the sides / bottom) | attached | floating
            property bool opaque: false            // no transparency in the shell: bar, menus, widgets (apps keep theirs)
            property bool shellBlur: true          // compositor blur behind the bar, menus, toasts and OSD
            // app launcher (menus/Launcher.qml)
            property bool launcherIcons: true
            property bool launcherComments: true
            property string launcherSort: "usage"  // usage | name
            property int launcherMax: 8
            property var launcherUsage: ({})       // desktop entry id -> launches
            property bool launcherCalc: true       // "2+2" shows the result
            property bool launcherCommands: true   // "> cmd" runs a command
            property string launcherTerminal: "ghostty"   // for Terminal=true apps
            // wallpaper picker (menus/WallpaperPicker.qml -> ~/.local/bin/wallpaper-menu)
            property string wpStaticDir: ""        // "" = ~/Pictures/Wallpapers
            property string wpLiveDir: ""          // "" = ~/Videos/wallpaper-live
            property string wpTransition: "fade"   // awww transition type
            property real wpDuration: 0.7
            property bool wpLiveAudio: false
            property bool wpLivePause: true        // pause live wallpapers while covered
            property int wpColumns: 4
            property string wpOrder: "name"      // picker order: name | name_desc | random
            // colour theme (Settings > Themes, core/Palettes.qml + services/Themes.qml)
            property string themeMode: "dynamic"   // default | dynamic | preset
            property string themePreset: "nord"    // core/Palettes.qml presets
            property var themePalette: null        // last valid wpgtk palette + the wallpaper / monitor it came from
            property bool themeVscode: true        // workbench.colorCustomizations of VS Code follow the theme
            property var nothing: ({})             // Nothing theme: runtime overrides of the Nix defaults (core/Nothing.qml)
            property bool nothingLookDone: false   // the theme's bar look (left, frame) was applied once (core/Nothing.qml)
            property bool themeFollow: true        // dynamic theme regenerates on every wallpaper change (off: only on request)
            // microphone effects (Settings > Microphone, services/MicFx.qml)
            property bool micNoise: false          // noise suppression on (the engine below, when it is installed)
            property int micNoiseLevel: 50         // RNNoise VAD threshold %: higher cuts more (and more of quiet speech)
            property string micNoiseEngine: "rnnoise"   // MicFx.engines id: one noise suppressor at a time
            property var micNoiseParams: ({})      // { engine: { param: value } } over MicFx.engines[].params defaults
            property bool micEq: false
            property var micEqGains: [0, 0, 0, 0, 0]   // dB at 100 / 300 / 1k / 3k / 8k Hz
            property string micFxSource: ""        // physical mic node captured by the chain
            // output effects (Settings > Audio, services/AudioFx.qml)
            property bool audioFx: false
            property var audioEqGains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]   // dB, 31 Hz .. 16 kHz
            property int audioBass: 0              // bass boost, dB (low shelf at 90 Hz)
            property int audioBoost: 0             // volume boost, dB (pre-gain; may clip when high)
            property int audioVirt: 0              // virtualizer: distance (reverb, softer highs), %
            property int audioSpin: 0              // 8D: the music circles the head, %
            property int audioSpinSpeed: 8         // 8D: seconds per turn (2–30)
            property string audioFxTarget: ""      // physical output the chain plays into
            property bool welcomeDone: false
            property bool wpDefaultDone: false
            property var overrides: ({})
        }
    }
}
