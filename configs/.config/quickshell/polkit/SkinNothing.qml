import QtQuick
import "../core"
import "../components"

// Authentication dialog, Nothing theme: OLED black with the faint LED grid, the theme's type (Space Mono labels
// in spaced capitals, Space Grotesk for polkit's message) and its LEDs: a breathing LED says the agent is
// listening, each typed character lights one LED in the pill-shaped field, and a wrong password blinks the row
// in the alert red (the only red: an error). It switches on the way a dot-matrix display does - the card is
// revealed top to bottom in eight rows - and switches off the same way, faster.
Item {
    id: s
    property var d: null
    signal exited()
    readonly property int m: 24
    implicitWidth: 412 + 2 * m
    implicitHeight: card.height + 2 * m
    readonly property bool en: d ? d.en : true

    // ── switch on / off: a stepped top-to-bottom reveal ──
    property real t: 0
    readonly property real rows: Theme.dur(1) === 0 ? 1 : Math.ceil(t * 8) / 8
    Component.onCompleted: enter.start()
    NumberAnimation { id: enter; target: s; property: "t"; to: 1; duration: Theme.dur(280); easing.type: Easing.Linear }
    NumberAnimation { id: leave; target: s; property: "t"; to: 0; duration: Theme.dur(160); easing.type: Easing.Linear; onFinished: s.exited() }
    Connections {
        target: s.d
        function onLeavingChanged() {
            if (s.d.leaving) { enter.stop(); if (Theme.dur(160) === 0) s.exited(); else leave.start() }
            else { leave.stop(); enter.start() }
        }
    }

    component Label: Text {
        textFormat: Text.PlainText
        color: Nothing.dim
        font.family: Theme.font; font.pixelSize: 10
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 1.6
        elide: Text.ElideRight
    }
    component Pill: Rectangle {
        id: pill
        property string label: ""
        property bool primary: false
        property bool ready: true
        signal activated()
        width: pillText.implicitWidth + 36; height: 34
        radius: height / 2
        color: primary ? (pillMouse.pressed ? Nothing.dim : Theme.white) : pillMouse.containsMouse ? Nothing.raised : "transparent"
        border.width: primary ? 0 : 1
        border.color: pillMouse.containsMouse ? Nothing.muted : Nothing.line
        opacity: ready ? 1 : 0.35
        Behavior on color { ColorAnimation { duration: Theme.dur(110) } }
        Behavior on opacity { NumberAnimation { duration: Theme.dur(110) } }
        Text {
            textFormat: Text.PlainText
            id: pillText
            anchors.centerIn: parent
            text: pill.label
            color: pill.primary ? "#000000" : Theme.white
            font.family: Theme.font; font.pixelSize: 11
            font.capitalization: Font.AllUppercase; font.letterSpacing: 1.6
        }
        MouseArea { id: pillMouse; anchors.fill: parent; hoverEnabled: true; enabled: pill.ready; cursorShape: Qt.PointingHandCursor; onClicked: pill.activated() }
    }

    // the reveal: only the rows switched on so far are drawn
    Item {
        x: s.m; y: s.m
        width: card.width
        height: card.height * s.rows
        clip: true
        Rectangle {
            id: card
            width: 412
            height: col.implicitHeight + 52
            radius: 24
            color: "#000000"
            border.width: 1
            border.color: Nothing.line
            DotGrid { anchors.fill: parent; anchors.margins: 1; strength: 0.06 }

            Column {
                id: col
                x: 26; y: 26; width: parent.width - 52
                spacing: 16

                // ── header: a listening LED, what this is, the result ──
                Item {
                    width: parent.width; height: 14
                    PulseLed { id: led; anchors.verticalCenter: parent.verticalCenter; active: s.d !== null && s.d.waiting }
                    Label {
                        anchors { left: led.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        text: s.d && s.d.succeeded ? (s.en ? "Authorized" : "Autorizado") : (s.en ? "Authentication" : "Autenticação")
                        color: Theme.white
                    }
                    Label {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: "polkit"
                        color: Nothing.muted
                    }
                }

                // polkit's own message: what is being asked for
                Text {
                    width: parent.width
                    text: s.d ? s.d.message : ""
                    textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                    color: Theme.white
                    font.family: Theme.fontSans; font.pixelSize: 18; font.weight: Font.Light
                    wrapMode: Text.Wrap
                    maximumLineCount: 5
                    elide: Text.ElideRight
                    lineHeight: 1.12
                }
                Column {
                    width: parent.width
                    spacing: 5
                    Label {
                        width: parent.width
                        visible: s.d !== null && s.d.identity !== ""
                        text: (s.en ? "As " : "Como ") + (s.d ? s.d.identity : "") + (s.d && s.d.canChoose ? "  ·  tab" : "")
                        textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                        color: Nothing.dim
                        MouseArea { anchors.fill: parent; enabled: s.d !== null && s.d.canChoose; cursorShape: Qt.PointingHandCursor; onClicked: s.d.nextIdentity() }
                    }
                    Label {
                        width: parent.width
                        visible: s.d !== null && s.d.actionId !== ""
                        text: s.d ? s.d.actionId : ""
                        textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                        color: Nothing.muted
                        font.capitalization: Font.MixedCase
                        font.letterSpacing: 0.4
                    }
                }

                // ── the field: one LED per character ──
                Rectangle {
                    id: field
                    width: parent.width; height: 48
                    radius: height / 2
                    color: Nothing.surface
                    border.width: 1
                    border.color: blink.running ? Nothing.alert : s.d && s.d.text !== "" ? Palettes.alpha("#ffffff", 0.45) : Nothing.line
                    Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: s.d.focusInput() }

                    property bool failLit: false
                    SequentialAnimation {
                        id: blink
                        PropertyAction { target: field; property: "failLit"; value: true }
                        PauseAnimation { duration: Theme.dur(110) }
                        PropertyAction { target: field; property: "failLit"; value: false }
                        PauseAnimation { duration: Theme.dur(90) }
                        PropertyAction { target: field; property: "failLit"; value: true }
                        PauseAnimation { duration: Theme.dur(110) }
                        PropertyAction { target: field; property: "failLit"; value: false }
                        PauseAnimation { duration: Theme.dur(900) }
                    }
                    Connections { target: s.d; function onFailsChanged() { blink.restart() } }

                    Label {
                        anchors { left: parent.left; leftMargin: 22; right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                        visible: !s.d || s.d.text === ""
                        textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                        text: !s.d ? "" : s.d.busy ? (s.en ? "Checking" : "Verificando")
                            : blink.running ? (s.en ? "Wrong — try again" : "Incorreta — tente de novo")
                            : s.d.prompt || (s.en ? "Password" : "Senha")
                        color: blink.running ? Nothing.alert : s.d && s.d.busy ? Theme.white : Nothing.muted
                        font.pixelSize: 11
                    }
                    // the failed attempt: a row of LEDs flashing red
                    Row {
                        anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                        visible: blink.running
                        spacing: 5
                        Repeater { model: 5; delegate: Led { width: 6; height: 6; lit: field.failLit; litColor: Nothing.alert } }
                    }
                    Row {
                        anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                        visible: s.d !== null && s.d.masked && s.d.text !== ""
                        spacing: 6
                        Repeater {
                            model: s.d ? Math.min(s.d.text.length, 30) : 0
                            delegate: Led { width: 8; height: 8; lit: true; litColor: s.d && s.d.busy ? Nothing.muted : Theme.white }
                        }
                    }
                    Text {
                        textFormat: Text.PlainText
                        anchors { left: parent.left; leftMargin: 22; right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                        visible: s.d !== null && !s.d.masked && s.d.text !== ""
                        text: s.d ? s.d.text : ""
                        color: Theme.white
                        font.family: Theme.font; font.pixelSize: 13
                        elide: Text.ElideLeft
                    }
                }

                Label {
                    width: parent.width
                    visible: s.d !== null && s.d.note !== ""
                    text: s.d ? s.d.note : ""
                    textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                    color: s.d && s.d.noteError ? Nothing.alert : Nothing.dim
                    wrapMode: Text.Wrap; elide: Text.ElideNone
                }

                Item {
                    width: parent.width; height: 34
                    Row {
                        anchors.right: parent.right
                        spacing: 10
                        Pill { label: s.en ? "Cancel" : "Cancelar"; onActivated: s.d.cancel() }
                        Pill { primary: true; label: s.en ? "Authenticate" : "Autenticar"; ready: s.d !== null && s.d.waiting && s.d.text !== ""; onActivated: s.d.submit() }
                    }
                }
            }
        }
    }
}
