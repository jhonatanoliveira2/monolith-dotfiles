import QtQuick
import "../core"

// The authentication dialog of the shell's polkit agent (polkit/Polkit.qml), without its window: the logic both
// themes share. It holds the flow (Quickshell.Services.Polkit AuthFlow), the hidden input that receives the
// typing, the states and the keys. What it looks like is the theme's skin (SkinDefault.qml / SkinNothing.qml),
// which reads the state from `d` and calls back submit() / cancel() / nextIdentity(). AuthWindow.qml puts it in a
// layer-shell surface; tests/qml/ui.qml builds it alone.
//
// The response goes straight to AuthFlow.submit(), which hands it to polkit's own helper (PAM runs there, not
// here): nothing is validated, stored, logged or passed on a command line, and the field is emptied the moment
// it is submitted, after a failure and when the request ends. The flow turns null when the request ends (also
// when the caller goes away while the dialog is up): nothing here reads it then.
Item {
    id: d
    required property var flow                // the agent's current AuthFlow (null once it ended)
    property bool leaving: false              // set by Polkit.qml when the flow ends: the skin plays its exit
    signal gone()
    implicitWidth: skin.item ? skin.item.implicitWidth : 420
    implicitHeight: skin.item ? skin.item.implicitHeight : 260

    // ── state for the skins ──
    readonly property bool live: flow !== null && flow !== undefined
    readonly property string message: live ? flow.message : lastMessage
    property string lastMessage: ""
    readonly property string actionId: live ? flow.actionId : ""
    // PAM's standard prompt comes in the helper's language (usually "Password:"): shown in the shell's own;
    // any other prompt (a code, a fingerprint, a token) as it came
    readonly property string prompt: live && flow.inputPrompt ? localPrompt(flow.inputPrompt.replace(/:\s*$/, "").trim()) : ""
    function localPrompt(p) { return /^password$/i.test(p) ? Strings.t("password") : p }
    readonly property bool masked: !(live && flow.responseVisible)
    readonly property bool waiting: live && flow.isResponseRequired
    readonly property bool busy: live && !flow.isResponseRequired && !flow.isCompleted && submitted
    readonly property string note: live ? flow.supplementaryMessage : ""
    readonly property bool noteError: live && flow.supplementaryIsError
    property bool submitted: false            // a response is being checked
    property int fails: 0                     // grows on every failed attempt (the skins shake / flash)
    property bool succeeded: false
    readonly property var identities: live && flow.identities ? flow.identities : []
    readonly property bool canChoose: identities.length > 1
    function who(i) { return i ? String(i.displayName || i.name || "") : "" }
    readonly property string identity: live ? who(flow.selectedIdentity) : ""
    readonly property string text: input.text
    readonly property bool en: Settings.language === "en"

    function focusInput() { input.forceActiveFocus() }
    function submit() {
        if (!waiting || leaving || !flow) return
        const value = input.text
        input.text = ""
        submitted = true
        flow.submit(value)
    }
    function cancel() {
        input.text = ""
        if (flow && !flow.isCompleted) flow.cancelAuthenticationRequest()
    }
    function nextIdentity() {
        if (!canChoose || !flow) return
        const i = identities.indexOf(flow.selectedIdentity)
        flow.selectedIdentity = identities[(i + 1) % identities.length]
        input.text = ""
        focusInput()
    }

    Connections {
        target: d.flow
        ignoreUnknownSignals: true
        function onAuthenticationFailed() { d.submitted = false; d.fails++; input.text = "" }
        function onAuthenticationSucceeded() { d.submitted = false; d.succeeded = true; input.text = "" }
        function onAuthenticationRequestCancelled() { d.submitted = false; input.text = "" }
        function onIsResponseRequiredChanged() { if (d.flow && d.flow.isResponseRequired) { d.submitted = false; d.focusInput() } }
    }
    // reads `flow` itself, not `live`: a handler can run before the bindings that hang on the same change
    // (caller gone: `live` still true while the flow is already null)
    onFlowChanged: {
        input.text = ""
        if (flow) { lastMessage = flow.message; succeeded = false; submitted = false; fails = 0; Qt.callLater(focusInput) }
    }
    Component.onCompleted: { if (flow) lastMessage = flow.message; focusInput() }
    Component.onDestruction: input.text = ""

    // receives the typing; the skins draw the field (dots / LEDs, or the text when the prompt is not secret)
    TextInput {
        id: input
        width: 1; height: 1
        opacity: 0
        focus: true
        echoMode: d.masked ? TextInput.Password : TextInput.Normal
        readOnly: !d.waiting || d.leaving
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        maximumLength: 512
        onAccepted: d.submit()
        Keys.onEscapePressed: d.cancel()
        Keys.onTabPressed: d.nextIdentity()
    }

    Loader {
        id: skin
        anchors.fill: parent
        source: Theme.nothing ? "SkinNothing.qml" : "SkinDefault.qml"
        // a skin that loads while the dialog leaves (the theme changed then) has no exit to play: done at once
        onLoaded: { item.d = d; if (d.leaving) d.gone() }
    }
    // the skin tells when its exit has played
    Connections { target: skin.item; ignoreUnknownSignals: true; function onExited() { d.gone() } }
}
