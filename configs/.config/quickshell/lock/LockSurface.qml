import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// One lock surface per monitor (lock.qml); what it shows is lock/LockContent.qml. The main monitor
// (MONOLITH_LOCK_PRIMARY, from lock.sh: Hyprland's cursor:default_monitor, else the focused one) gets the whole
// dashboard, the others the clock and the date. The default theme's background is the screenshot lock.sh took
// of this monitor before locking.
WlSessionLockSurface {
    id: surf
    required property QtObject auth
    readonly property string primaryName: Quickshell.env("MONOLITH_LOCK_PRIMARY") || ""
    color: Theme.nothing ? "#000000" : Theme.background
    LockContent {
        anchors.fill: parent
        auth: surf.auth
        screenName: surf.screen ? surf.screen.name : ""
        primary: surf.primaryName === "" || screenName === surf.primaryName
        shot: !surf.screen ? "" : (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/monolith-lock/" + surf.screen.name + ".ppm"
    }
}
