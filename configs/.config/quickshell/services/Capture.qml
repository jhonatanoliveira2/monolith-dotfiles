pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../capture/shot.js" as Shot

// Screenshots and screen recordings, run by the shell (capture/: overlay, card, editor; modules/RecButton.qml).
//  - start(mode): grim writes the focused monitor's frame (PPM: no compression, ~90 ms) to the runtime dir and
//    hyprctl lists the monitor and its windows; then the overlay opens over that frozen frame. The same file is
//    the overlay's background, the loupe's pixels and colour, and what a capture without a timer crops (in the
//    overlay, with grabToImage), so what was seen is what is saved. Quickshell's ScreencopyView could replace
//    grim for the frame, but the loupe's colour and the crop would then need a GPU read-back of the view on each
//    pointer move; one decoded file serves all three.
//  - with a timer (or with the frozen frame switched off) the live screen is captured with grim -g after the
//    countdown, once the overlay is gone.
//  - recordings: gpu-screen-recorder, started detached (it survives a reload of the shell) with its pid in
//    $XDG_RUNTIME_DIR/monolith-gsr.pid, the same file hypr/scripts/toggle-gsr.sh (the binding without the shell)
//    uses, so either one stops what the other started. The recorder picks the GPU that drives the monitor; nothing
//    here asks a GPU anything (a suspended dGPU stays asleep, B-08).
//  - where a screenshot goes: ~/.local/bin/monolith-shots path classifies it (the window it shows: Steam app id,
//    process, class, title, fullscreen) and returns a free path in <folder>/<game or app>/ BEFORE the image is
//    written, so the card, the editor and the clipboard never see it move. Without the tool, the top of the folder.
//    monolith-shots sort files what is left at the top and the old places, and sets duplicates aside (never deletes).
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string run: runtime + "/monolith-capture"
    readonly property string pidFile: runtime + "/monolith-gsr.pid"
    readonly property string infoFile: runtime + "/monolith-gsr.info"      // "<start, ms>\t<file>"
    // the red of a recording (the dot, the flash): the Nothing alert red, the colour theme's red otherwise
    readonly property color recColor: Theme.nothing ? Nothing.alert : (Theme.p.ansi ? Theme.p.ansi[1] : "#e06c75")

    // ── folders: Settings > Capture, else ~/Pictures/Screenshots and the XDG videos folder (else ~/Videos) ──
    property string userDirs: ""
    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || root.home + "/.config") + "/user-dirs.dirs"
        printErrors: false
        onLoaded: root.userDirs = text()
    }
    readonly property string picturesDir: Settings.captureDir.trim() !== "" ? Shot.expandHome(Settings.captureDir, home)
        : home + "/Pictures/Screenshots"
    readonly property string shots: home + "/.local/bin/monolith-shots"
    readonly property string videosDir: Settings.recordDir.trim() !== "" ? Shot.expandHome(Settings.recordDir, home)
        : (Shot.userDir(userDirs, "VIDEOS", home) || home + "/Videos")

    // ── the overlay ──
    property bool busy: false                // grim is taking the frame
    property bool open: false                // the overlay is up
    property string screenName: ""
    property string frame: ""                // the frozen frame (PPM)
    property var box: ({ x: 0, y: 0, width: 0, height: 0 })   // the monitor, layout pixels
    property var wins: []                    // windows on it (capture/shot.js windowsOn)
    property int mode: 0                     // Shot.modes
    property int delay: 0                    // Shot.delays

    function start(modeName) {
        if (busy) return
        if (countdown > 0) { cancelTimer(); return }        // the binding again during a countdown cancels it
        if (open) { close(); return }
        if (modeName === "record") {
            if (recording || recStarting) { stopRecording(); return }
            wantRecord = true; poll()                       // one started elsewhere (toggle-gsr.sh) is stopped too
            return
        }
        openOverlay(modeName)
    }
    property bool wantRecord: false
    function openOverlay(modeName) {
        screenName = Popups.focusedScreen()
        if (screenName === "") return
        const menu = Popups.current !== "" || Popups.overlay !== ""          // menus fade out in ~220 ms
        Popups.close(); Popups.closeOverlay()
        mode = Math.max(0, Shot.modes.indexOf(modeName || "region"))
        delay = 0                                           // the timer is chosen each time (T), never left on
        busy = true
        // nothing of ours may be in the frozen frame: the last card and flash go, and grim waits until whatever the
        // shell just hid (the card, the previous overlay, the editor, a menu) has faded out
        if (cardShown || flashing) { cardShown = false; flashing = false; hiddenAt = Date.now() }
        freezeLater.interval = menu ? 320 : Math.max(1, 320 - (Date.now() - hiddenAt))     // the card fades in 260 ms
        freezeLater.restart()
    }
    property int grimTimeout: 5              // s: a grim that hangs would leave `busy` set and no capture possible
    property real hiddenAt: 0                // when the shell last hid one of its capture windows
    Timer { id: freezeLater; onTriggered: root.freezeNow() }
    function freezeNow() {
        freeze.next = run + "/frame-" + Date.now() + ".ppm"
        freeze.exec(["sh", "-c", 'umask 077; mkdir -p "$1" && rm -f "$1"/frame-*.ppm && timeout -k 1 "$4" grim -t ppm -o "$2" "$3" '
            + '&& timeout 5 hyprctl -j monitors && printf "\\n@@\\n" && timeout 5 hyprctl -j clients', "sh", run, screenName, freeze.next, String(grimTimeout)])
    }
    function close() { if (open) hiddenAt = Date.now(); open = false }

    Process {
        id: freeze
        property string next: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false
                const l = Shot.parseLayout(text, root.screenName)
                if (!l.monitor) { Notifs.toast(Strings.t("capFailed"), Strings.t("capFailedBody")); return }
                root.box = Shot.monitorBox(l.monitor)
                root.wins = Shot.windowsOn(l.clients, l.monitor)
                root.frame = freeze.next
                root.open = true
            }
        }
    }

    // ── firing ──
    // what the next capture is: { rect (local, layout px), rec, full, edit }
    property var pending: null
    property int countdown: 0                // seconds left on the timer (0 = none)
    property var countRect: null             // where the countdown shows

    // The overlay calls this for a recording, or a screenshot of the live screen (timer, or no frozen frame);
    // without them it crops the frame itself (reserve() + saved()).
    function fire(rect, rec, full, edit, address) {
        pending = { rect: rect, rec: rec, full: full, edit: edit, address: address || "" }
        open = false
        const s = Shot.delays[delay]
        if (s > 0) { countRect = rect; countdown = s; tick.restart() }
        else afterHide.restart()            // the overlay is unmapped on the next frame
    }
    function cancelTimer() { tick.stop(); countdown = 0; pending = null }
    Timer {
        id: tick
        interval: 1000; repeat: true
        onTriggered: { root.countdown--; if (root.countdown <= 0) { stop(); afterHide.restart() } }
    }
    Timer {
        id: afterHide
        interval: 180
        onTriggered: {
            const p = root.pending
            root.pending = null
            if (!p) return
            if (p.rec) root.record(p)
            else root.shootLive(p)
        }
    }

    // a unique path "$f" in dir $1 for name $2 + extension $3 (recordings)
    readonly property string uniq: 'mkdir -p "$1" || exit 1; f="$1/$2.$3"; n=1; while [ -e "$f" ]; do f="$1/$2-$n.$3"; n=$((n+1)); done; '
    function base() { return Shot.fileName(Settings.captureName, new Date(), "") }

    // the screenshot's path "$f": $1 dir  $2 name  $3 ext  $4 monolith-shots  $5 grim geometry  $6... its options.
    // The folder of the game / app it shows; without the tool (or if it fails) a free name at the top of the folder.
    readonly property string pick: 'd=$1 n=$2 e=$3 t=$4 g=$5; shift 5; f=$(timeout 5 "$t" path --root "$d" --name "$n" --ext "$e" "$@" 2>/dev/null) '
        + '&& [ -n "$f" ] || { mkdir -p "$d" || exit 1; f="$d/$n.$e"; k=1; while [ -e "$f" ]; do f="$d/$n-$k.$e"; k=$((k+1)); done; }; '
    function pickArgs(rect, full, address, geometry) {
        // a window picked is a window capture even when it fills the monitor (monolith-shots gives it its folder)
        const kind = Shot.modes[mode] === "window" && address ? "window" : full ? "screen" : "region"
        return ["sh", picturesDir, base(), "png", shots, geometry || ""].concat(Shot.sortArgs({
            kind: kind, rect: rect, box: box, monitor: screenName, address: address,
            sort: Settings.captureSort, by: Settings.captureSortBy, split: Settings.captureSortKind }))
    }

    // a capture without a timer: the overlay asks for a path, crops the frame into it and calls saved()
    property var reserveCb: null
    function reserve(cb, rect, full, address) {
        reserveCb = cb
        reserveProc.exec(["sh", "-c", pick + 'printf %s "$f"'].concat(pickArgs(rect, full, address, "")))
    }
    Process {
        id: reserveProc
        stdout: StdioCollector { onStreamFinished: { const cb = root.reserveCb; root.reserveCb = null; if (cb) cb(text) } }
    }

    function shootLive(p) {
        live.job = p
        live.exec(["sh", "-c", pick + '{ timeout -k 1 ' + grimTimeout + ' grim -g "$g" "$f" || { rm -f "$f"; false; }; } && printf %s "$f"']
            .concat(pickArgs(p.rect, p.full, p.address, Shot.grimGeometry(p.rect, box.x, box.y))))
    }
    Process {
        id: live
        property var job: null
        stdout: StdioCollector {
            onStreamFinished: {
                const p = live.job
                if (text === "") { Notifs.toast(Strings.t("capFailed"), Strings.t("capFailedBody")); return }
                root.saved(text, p.rect, Math.round(p.rect.width * root.frameScale), Math.round(p.rect.height * root.frameScale), p.edit)
            }
        }
    }
    property real frameScale: 1              // frame pixels per layout pixel (the overlay sets it)

    // ── after a capture: clipboard, sound, flash, card ──
    property string lastPath: ""
    property string cardPath: ""
    property string cardKind: "image"        // image | video
    property string cardDims: ""
    property string cardWhat: ""
    property var cardRect: null              // the flash (local to cardScreen)
    property bool cardRec: false
    property string cardScreen: ""
    property int cardSerial: 0               // a new capture restarts the flash and the card
    property bool cardShown: false
    property bool flashing: false            // the flash around what was captured (0.9 s)
    function flash() { if (cardRect) { flashing = true; flashTimer.restart() } }
    Timer { id: flashTimer; interval: 900; onTriggered: root.flashing = false }

    function saved(path, rect, pw, ph, edit) {
        lastPath = path
        if (Settings.captureCopy) Quickshell.execDetached(["sh", "-c", 'wl-copy -t image/png < "$1"', "sh", path])
        if (Settings.captureSound) sound()
        sortSoon.restart()                  // anything left at the top of the folder (this capture is not touched)
        if (edit) { openEditor(path); return }
        showCard(path, "image", pw + "×" + ph, rect, false)
    }
    // also `qs ipc call screenshot notify <file>` (a capture made without the shell's overlay)
    function showCard(path, kind, dims, rect, rec) {
        cardPath = path; cardKind = kind; cardDims = dims || ""; cardRect = rect || null; cardRec = !!rec
        const what = kind === "video" ? "capVideo" : rect ? ["capRegion", "capWindow", "capScreen", "capRecord"][mode] : "screenshot"
        const folder = kind === "video" ? "" : Shot.folderOf(path, picturesDir)        // where it was filed
        cardWhat = Strings.t(what) + (folder !== "" ? " · " + folder : "") + " · " + Qt.formatTime(new Date(), "hh:mm")
        cardScreen = rect && screenName !== "" ? screenName : Popups.focusedScreen()
        cardSerial++
        flash()
        cardShown = Settings.captureCard > 0
    }
    function hideCard() { if (cardShown) hiddenAt = Date.now(); cardShown = false }
    function openFile(path) { Quickshell.execDetached(["xdg-open", path]); hideCard() }
    function copyPath(path) { Quickshell.execDetached(["wl-copy", path]); hideCard() }
    function remove(path) {
        Quickshell.execDetached(["rm", "-f", "--", path])
        if (lastPath === path) lastPath = ""
        hideCard()
    }
    function copyColor(hex) {
        Quickshell.execDetached(["wl-copy", hex])
        close()
        Notifs.toast(Strings.t("capColor"), hex)
    }
    // freedesktop's screen-capture sound with PipeWire's player, when the sound theme is installed
    function sound() {
        Quickshell.execDetached(["sh", "-c", 'IFS=:; for d in ${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do '
            + 'f="$d/sounds/freedesktop/stereo/screen-capture.oga"; [ -f "$f" ] && exec pw-play "$f"; done'])
    }

    // ── sorting (monolith-shots sort): what is at the top of the folder and in the old places (~/Pictures, the XDG
    // pictures folder) goes to its folder, exact duplicates to _duplicates; nothing younger than 30 s is touched.
    // On its own: once per session and a moment after each capture, only with sorting on; by hand: Settings > Capture.
    property bool sortManual: false
    function sortNow(manual) {
        if (sortProc.running) return
        sortManual = !!manual
        sortProc.exec(["sh", "-c", 't=$1; shift; [ -x "$t" ] || exit 3; exec nice -n 10 "$t" sort --json "$@"', "sh", shots,
                       "--root", picturesDir].concat(Settings.captureSort
                           ? ["--by", Settings.captureSortBy].concat(Settings.captureSortKind ? ["--split-kind"] : [])
                           : ["--no-sort"]))
    }
    function undoSort() {
        if (!sortProc.running)
            sortProc.exec(["sh", "-c", 't=$1; [ -x "$t" ] || exit 3; exec "$t" undo --json', "sh", shots])
    }
    Process {
        id: sortProc
        stdout: StdioCollector {
            onStreamFinished: {
                let r = null
                try { r = JSON.parse(text) } catch (e) { r = null }
                const manual = root.sortManual
                root.sortManual = false
                if (!r) { if (manual) Notifs.toast(Strings.t("capSortFailed"), Strings.t("capSortNoTool")); return }
                if (r.undone !== undefined) {
                    Notifs.toast(Strings.t("capSortUndone"), Strings.t("capSortBack").replace("%1", r.undone)); return
                }
                if (r.busy) return
                if ((r.moved || 0) + (r.duplicates || 0) > 0 || manual)
                    Notifs.toast((r.moved || 0) + (r.duplicates || 0) > 0 ? Strings.t("capSorted") : Strings.t("capSortNothing"),
                                 Strings.t("capSortBody").replace("%1", r.moved || 0).replace("%2", r.duplicates || 0))
            }
        }
    }
    Timer { id: sortSoon; interval: 3000; onTriggered: if (Settings.captureSort) root.sortNow(false) }
    Timer { interval: 20000; running: Settings.loaded; onTriggered: if (Settings.captureSort) root.sortNow(false) }

    // ── the editor ──
    property bool editing: false
    property string editPath: ""
    property string editScreen: ""
    function openEditor(path) { hideCard(); editPath = path; editScreen = screenName || Popups.focusedScreen(); editing = true }
    function editorSaved(path) {
        if (Settings.captureCopy) Quickshell.execDetached(["sh", "-c", 'wl-copy -t image/png < "$1"', "sh", path])
        closeEditor()
    }
    function closeEditor() { if (editing) hiddenAt = Date.now(); editing = false }

    // ── recording ──
    property bool recording: false
    property bool recStarting: false
    property string recFile: ""
    property real recSince: 0
    function record(p) {
        const target = p.full ? ["-w", screenName] : ["-w", "region", "-region", Shot.gsrRegion(p.rect, box.x, box.y)]
        const args = target.concat(Shot.recArgs({ audio: Settings.recordAudio, fps: Settings.recordFps, quality: Settings.recordQuality,
                                                  cursor: Settings.recordCursor, codec: Settings.recordCodec }))
        recStarting = true
        cardRect = p.rect; cardRec = true; cardScreen = screenName; cardSerial++; flash()   // the red flash, no card
        // $1 dir  $2 name  $3 ext  $4 pid file  $5 info file  $6 log  $7... the recorder's options
        Quickshell.execDetached(["bash", "-c", 'pf=$4 inf=$5 log=$6; set -- "$1" "$2" "$3" "${@:7}"; ' + uniq
            + 'command -v gpu-screen-recorder >/dev/null || { echo "gpu-screen-recorder: not found" >"$log"; exit 127; }; '
            + 'shift 3; printf "%s\\t%s\\n" "$(date +%s%3N)" "$f" >"$inf"; echo $$ >"$pf"; exec gpu-screen-recorder "$@" -o "$f" >"$log" 2>&1',
            "bash", videosDir, base(), "mp4", pidFile, infoFile, run + "/rec.log"].concat(args))
        firstPoll.restart()
    }
    // sets $pid and succeeds when the pid file ($1) names a live recorder: one that died leaves its file behind, and
    // the number may belong to any other program by then
    readonly property string recorderAlive: 'pid=$(cat "$1" 2>/dev/null); case $pid in "" | *[!0-9]*) false ;; '
        + '*) tr "\\0" " " <"/proc/$pid/cmdline" 2>/dev/null | grep -q gpu-screen-recorder ;; esac'
    function stopRecording() {
        Quickshell.execDetached(["sh", "-c", recorderAlive + ' && kill -INT "$pid"; rm -f "$1" "$2"', "sh", pidFile, infoFile])
        const f = recFile
        recording = false; recStarting = false
        if (f !== "") showCard(f, "video", "", null, false)
        recFile = ""
    }
    // is a recorder running (started here or by toggle-gsr.sh)? "up", then "<start>\t<file>", when it is
    function poll() {
        if (!pollProc.running)
            pollProc.exec(["sh", "-c", recorderAlive + ' && { echo up; cat "$2" 2>/dev/null; }; true', "sh", pidFile, infoFile])
    }
    Process {
        id: pollProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n"), up = lines[0] === "up"
                if (up) {
                    const i = (lines[1] || "").split("\t")
                    root.recSince = Number(i[0]) || root.recSince || Date.now()
                    root.recFile = i[1] || root.recFile
                } else if (root.recStarting) {
                    failLog.exec(["sh", "-c", 'tail -n 3 "$1" 2>/dev/null', "sh", root.run + "/rec.log"])
                }
                root.recording = up
                root.recStarting = false
                if (root.wantRecord) {
                    root.wantRecord = false
                    if (up) root.stopRecording(); else root.openOverlay("record")
                }
            }
        }
    }
    Process {
        id: failLog
        stdout: StdioCollector {
            onStreamFinished: Notifs.toast(Strings.t("capRecFailed"), text.indexOf("not found") >= 0 ? Strings.t("capNoRecorder") : text.trim().split("\n").pop() || "")
        }
    }
    Timer { id: firstPoll; interval: 1500; onTriggered: root.poll() }
    Timer { interval: 3000; repeat: true; running: root.recording; onTriggered: root.poll() }
    Component.onCompleted: poll()
}
