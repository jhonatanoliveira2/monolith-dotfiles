import QtQuick
import Quickshell
import Quickshell.Services.Pam

// Password check of the lock screen (lock.qml), on its own so tests/test-shell.sh can run it against a PAM
// service of its own (tests/qml/lockauth.qml). The field (lock/PasswordField.qml) writes `buffer`; submit()
// hands PAM a copy of it, taken at that moment: PAM asks for the password later (its conversation runs in a
// thread of its own), and the old code answered with `buffer` itself, which the field had cleared by then, so
// PAM always got an empty password (and pam_faillock locked the account after three tries).
QtObject {
    id: gate
    property string config: "login"            // the PAM service (lock.sh: hyprlock's own when present, else login)
    property string configDirectory: ""         // "" = PAM's own folder (tests point it at theirs)
    property string buffer: ""
    property bool fail: false
    property bool leaving: false        // accepted: the surfaces fade out, then the lock is released
    property string note: ""            // what PAM said besides the prompt (e.g. faillock's "account locked")
    property int attempt: 0             // grows on every failure (the field shakes)
    readonly property bool busy: pam.active
    property string secret: ""          // the password being checked (the copy submit() took)
    property bool pending: false        // one answer per try: PAM may report a failure both as error and completed
    signal accepted()

    function submit() {
        if (buffer === "" || pam.active || leaving) return
        secret = buffer; pending = true
        note = ""; fail = false
        if (configDirectory !== "") pam.configDirectory = configDirectory
        if (!pam.start()) failed("start")
    }
    function failed(why) {
        if (!pending) return
        pending = false; secret = ""; buffer = ""
        fail = true; attempt++
        if (why) console.warn("[lock] PAM:", why)
    }

    readonly property PamContext pam: PamContext {
        config: gate.config
        onResponseRequiredChanged: if (responseRequired) respond(gate.secret)
        onPamMessage: if (!responseRequired && message) gate.note = message
        onCompleted: result => {
            if (result === PamResult.Success) {
                gate.pending = false; gate.secret = ""; gate.buffer = ""
                gate.leaving = true; gate.accepted()
            } else gate.failed("")
        }
        onError: error => gate.failed(PamError.toString(error))
    }
}
