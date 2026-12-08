import QtQuick
import Quickshell
import "lock"

// Harness for tests/test-shell.sh: the lock screen's password check (lock/LockAuth.qml) against the PAM service
// "monolith-test" in MONOLITH_TEST_PAM_DIR, which accepts the password "s3cret" only (pam_exec). Each check clears
// the buffer right after submit(), as the field used to do: the password must still reach PAM.
// Prints "RESULT key=value" lines and quits.
ShellRoot {
    function r(k, v) { console.log("RESULT " + k + "=" + v) }
    readonly property string dir: Quickshell.env("MONOLITH_TEST_PAM_DIR")

    LockAuth { id: good; config: "monolith-test"; configDirectory: dir; onAccepted: r("goodAccepted", true) }
    LockAuth { id: bad; config: "monolith-test"; configDirectory: dir; property bool unlocked: false; onAccepted: unlocked = true }
    LockAuth { id: empty; config: "monolith-test"; configDirectory: dir }

    Component.onCompleted: {
        good.buffer = "s3cret"; good.submit(); good.buffer = ""
        r("goodBusy", good.busy)
        bad.buffer = "wrong"; bad.submit(); bad.buffer = ""
        empty.submit()
        r("emptyBusy", empty.busy)
    }
    Timer {
        interval: 4000; running: true
        onTriggered: {
            r("good", good.leaving + ":" + good.fail + ":" + good.attempt + ":" + (good.secret === "") + ":" + (good.buffer === ""))
            r("bad", bad.leaving + ":" + bad.fail + ":" + bad.attempt + ":" + (bad.secret === "") + ":" + (bad.buffer === ""))
            r("empty", empty.fail + ":" + empty.attempt)
            r("badAccepted", bad.unlocked)
            // a second try on the same context, now with the right password
            bad.buffer = "s3cret"; bad.submit()
            again.start()
        }
    }
    Timer { id: again; interval: 3000; onTriggered: { r("retry", bad.leaving + ":" + bad.attempt); Qt.quit() } }
}
