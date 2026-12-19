import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// One lock surface per monitor (lock.qml); what it shows is lock/LockContent.qml. The main monitor
// (MONOLITH_LOCK_PRIMARY, from lock.sh: Hyprland's cursor:default_monitor, else the focused one) gets the whole
// screen, the others the time and the date. The background is this monitor behind the lock: the screenshot
// lock.sh took before locking (default theme), or the wallpaper it shows, noted by lock.sh (Nothing theme).
WlSessionLockSurface {
    id: surf
    required property QtObject auth
    readonly property string primaryName: Quickshell.env("MONOLITH_LOCK_PRIMARY") || ""
    readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/monolith-lock"
    color: Theme.nothing ? "#000000" : Theme.background
    LockContent {
        anchors.fill: parent
        auth: surf.auth
        screenName: surf.screen ? surf.screen.name : ""
        primary: surf.primaryName === "" || screenName === surf.primaryName
        shot: !surf.screen ? "" : surf.runDir + "/" + surf.screen.name + ".ppm"
        wallNote: !surf.screen ? "" : surf.runDir + "/" + surf.screen.name + ".wall"
    }
}
