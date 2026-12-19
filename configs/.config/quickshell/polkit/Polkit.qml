import QtQuick
import Quickshell
import Quickshell.Services.Polkit
import "../core"
import "../services"

// The session's polkit authentication agent (Quickshell.Services.Polkit). polkitd stays the authority: it
// decides what needs a password and runs the check (its helper, through PAM); this agent only shows the request
// and passes the answer back. One agent per session: the shell registers itself at startup, and the external
// one MONOLITH used before (lxqt-policykit-agent) is no longer started. If registration fails (another agent
// already holds the session, polkitd is not running), the reason goes to the log, a toast says so once, and the
// agent tries again later with growing pauses, so it takes over when the other one goes away.
// MONOLITH_POLKIT=0 leaves the session without it (a test session, or another agent preferred).
Scope {
    id: root
    readonly property bool wanted: Quickshell.env("MONOLITH_POLKIT") !== "0"
    property int fails: 0
    property bool warned: false
    readonly property var agent: loader.item
    readonly property bool registered: !!agent && agent.isRegistered
    readonly property var flow: agent ? agent.flow : null

    LazyLoader {
        id: loader
        active: root.wanted
        PolkitAgent {
            onIsRegisteredChanged: {
                console.log("[polkit] agent", isRegistered ? "registered at " + path : "unregistered")
                if (isRegistered) { root.fails = 0; check.stop(); retry.stop() } else if (loader.active) check.restart()
            }
            onAuthenticationRequestStarted: console.log("[polkit] request:", flow ? flow.actionId : "")
        }
        onActiveChanged: if (active) check.restart()
    }
    Component.onCompleted: if (wanted) check.restart()

    // registration result: checked a moment after the agent is created; on failure, recreated later
    Timer {
        id: check
        interval: 4000
        onTriggered: {
            if (!root.wanted || root.registered) return
            root.fails++
            console.warn("[polkit] the agent could not register (another agent holds this session, or polkitd is not running); try", root.fails)
            if (!root.warned) {
                root.warned = true
                Notifs.toast(Strings.t("pkNoAgent"), Strings.t("pkNoAgentBody"))
            }
            retry.interval = Math.min(300000, 15000 * Math.pow(2, Math.min(root.fails - 1, 5)))
            retry.restart()
        }
    }
    Timer {
        id: retry
        // never drops an agent that registered meanwhile, nor one with a request on screen
        onTriggered: {
            if (root.registered || root.shown) return
            loader.active = false
            Qt.callLater(() => { loader.active = root.wanted })
        }
    }

    // the dialog: up while a request is open, kept until its exit animation has played
    property var shown: null                  // the flow on screen
    property bool closing: false
    onFlowChanged: {
        if (flow) { closing = false; shown = flow }
        else if (shown) closing = true
    }
    LazyLoader {
        active: root.shown !== null
        AuthWindow {
            flow: root.flow
            leaving: root.closing
            // only while closing: a late `exited` must not take down the dialog of a request that came after
            onGone: if (root.closing) { root.closing = false; root.shown = null }
        }
    }
}
