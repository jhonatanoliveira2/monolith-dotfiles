import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "core"
import "lock"

// MONOLITH lock screen: a Quickshell process of its own (`quickshell -p ~/.config/quickshell/lock.qml`), started
// by hypr/scripts/lock.sh (SUPER+Z, hypridle, `loginctl lock-session`), which falls back to hyprlock when this
// cannot lock. Being separate, a crash or a reload of the shell never unlocks the screen; if this process dies
// while locked, Hyprland keeps the session locked and lock.sh starts hyprlock over it
// (misc:allow_session_lock_restore). It reads the shell's preferences but never writes them
// (MONOLITH_SETTINGS_READONLY=1), and asks the network for nothing
// (but for the connection check of the network card, on a click).
//
// The password goes to PAM (lock/LockAuth.qml) through the service named in MONOLITH_LOCK_PAM (lock.sh:
// hyprlock's own /etc/pam.d/hyprlock when present, else "login"). When PAM accepts it, the surfaces fade out, the lock is
// released and the process quits with code 0.
ShellRoot {
    id: root
    settings.watchFiles: false      // a reload would re-create the lock surfaces under the user's hands

    readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/monolith-lock"

    LockAuth {
        id: gate
        config: Quickshell.env("MONOLITH_LOCK_PAM") || "login"
        onAccepted: unlockSoon.start()
    }
    // how long the screen takes to leave (lock/LockPanel.qml, lock/LockNothing.qml: the same in both themes), plus a frame
    Timer { id: unlockSoon; interval: Theme.dur(580) + 20; onTriggered: lock.locked = false }

    WlSessionLock {
        id: lock
        locked: true
        // tells lock.sh the session is locked (its watchdog falls back to hyprlock when this never comes)
        onSecureChanged: {
            if (secure) Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && : > "$1/secure"', "sh", root.runDir])
            else Qt.quit()          // released (Quickshell 0.3.2 reports it through `secure`, not `locked`)
        }
        LockSurface { auth: gate }
    }
}
