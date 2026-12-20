import QtQuick
import "../core"
import "../components"

// Authentication dialog, default theme: the shell's own panel (translucent near-black, hairline border, the
// theme's font and palette), compact. A lock disc beside the title turns into a check when polkit accepts;
// the field shakes and its border takes the alert colour on a wrong password. It arrives with an exponential
// ease-out (a 0.96 scale and a fade) and leaves faster than it came.
Item {
    id: s
    property var d: null
    signal exited()
    readonly property int m: 28                       // room for the shadow around the card
    implicitWidth: 404 + 2 * m
    implicitHeight: card.height + 2 * m
    readonly property bool en: d ? d.en : true
    readonly property color failColor: Theme.p.ansi ? Theme.p.ansi[1] : Theme.alert

    // ── arrival / exit ──
    property real t: 0                                // 0 hidden .. 1 shown
    Component.onCompleted: enter.start()
    NumberAnimation { id: enter; target: s; property: "t"; to: 1; duration: Theme.dur(300); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
    NumberAnimation { id: leave; target: s; property: "t"; to: 0; duration: Theme.dur(150); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeIn
                      onFinished: s.exited() }
    Connections {
        target: s.d
        function onLeavingChanged() {
            if (s.d.leaving) { enter.stop(); if (Theme.dur(150) === 0) s.exited(); else leave.start() }
            else { leave.stop(); enter.start() }
        }
    }

    // shadow: offset below, soft (two layers, no blur pass)
    Rectangle { x: s.m + 2; y: s.m + 10; width: card.width - 4; height: card.height; radius: card.radius + 2; color: "#000000"; opacity: 0.18 * s.t }
    Rectangle { x: s.m - 4; y: s.m + 4; width: card.width + 8; height: card.height + 6; radius: card.radius + 6; color: "#000000"; opacity: 0.10 * s.t }

    Rectangle {
        id: card
        x: s.m; y: s.m
        width: 404
        height: col.implicitHeight + 44
        radius: Theme.menuRadius + 2
        color: Palettes.alpha(Theme.p.panel, Math.max(0.92, Config.menuOpacity))
        border.width: 1
        border.color: Theme.line
        opacity: s.t
        scale: 0.96 + 0.04 * s.t
        transformOrigin: Item.Center
        // a hairline of light along the top edge
        Rectangle { x: parent.radius; y: 1; width: parent.width - 2 * parent.radius; height: 1; color: Theme.tint(0.10) }

        Column {
            id: col
            x: 22; y: 22; width: parent.width - 44
            spacing: 14

            // ── who is asking ──
            Row {
                width: parent.width
                spacing: 14
                Rectangle {
                    id: disc
                    width: 40; height: 40; radius: 20
                    color: s.d && s.d.succeeded ? Theme.selected : Theme.tint(0.06)
                    border.width: 1
                    border.color: s.d && s.d.succeeded ? Theme.accent : Theme.line
                    Behavior on color { ColorAnimation { duration: Theme.dur(160) } }
                    Text {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: s.d && s.d.succeeded ? Theme.glyph.check : Theme.glyph.lock
                        color: Theme.white
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                        scale: s.d && s.d.succeeded ? 1.12 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.dur(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
                    }
                }
                Column {
                    width: parent.width - disc.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Txt {
                        width: parent.width
                        text: s.en ? "Authentication required" : "Autenticação necessária"
                        color: Theme.white
                        font.pixelSize: 15
                    }
                    Txt {
                        width: parent.width
                        visible: s.d !== null && s.d.identity !== ""
                        text: (s.en ? "As " : "Como ") + (s.d ? s.d.identity : "") + (s.d && s.d.canChoose ? (s.en ? "   ·   Tab: switch" : "   ·   Tab: trocar") : "")
                        textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                        color: Theme.grayMid
                        font.pixelSize: Theme.small; font.bold: false
                        MouseArea { anchors.fill: parent; enabled: s.d !== null && s.d.canChoose; cursorShape: Qt.PointingHandCursor; onClicked: s.d.nextIdentity() }
                    }
                }
            }

            // ── what for: polkit's own message, then the action id ──
            Text {
                width: parent.width
                text: s.d ? s.d.message : ""
                textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                color: Theme.grayLight
                font.family: Theme.fontSans; font.pixelSize: 13
                wrapMode: Text.Wrap
                maximumLineCount: 5
                elide: Text.ElideRight
                lineHeight: 1.15
            }
            Txt {
                width: parent.width
                visible: s.d !== null && s.d.actionId !== ""
                text: s.d ? s.d.actionId : ""
                textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                color: Theme.grayMid
                font.pixelSize: 10; font.bold: false
                opacity: 0.8
            }

            // ── the field ──
            Rectangle {
                id: field
                width: parent.width; height: 42
                radius: Theme.radius + 2
                color: Theme.tint(0.04)
                border.width: 1
                border.color: failFlash.running || (s.d && s.d.noteError) ? s.failColor
                    : s.d && s.d.text !== "" ? Theme.grayLight : Theme.line
                Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }
                property real shake: 0
                transform: Translate { x: field.shake }
                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: field; property: "shake"; to: -9; duration: Theme.dur(45) }
                    NumberAnimation { target: field; property: "shake"; to: 7; duration: Theme.dur(65) }
                    NumberAnimation { target: field; property: "shake"; to: -4; duration: Theme.dur(65) }
                    NumberAnimation { target: field; property: "shake"; to: 0; duration: Theme.dur(55) }
                }
                Timer { id: failFlash; interval: 1400 }
                Connections { target: s.d; function onFailsChanged() { shakeAnim.restart(); failFlash.restart() } }
                MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: s.d.focusInput() }

                // placeholder: the prompt polkit sent (PAM's "Password"), or what is happening
                Txt {
                    anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    visible: !s.d || s.d.text === ""
                    textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                    text: !s.d ? "" : s.d.busy ? (s.en ? "Checking…" : "Verificando…")
                        : s.d.succeeded ? (s.en ? "Authorized" : "Autorizado")
                        : failFlash.running ? (s.en ? "Try again" : "Tente de novo")
                        : s.d.prompt || (s.en ? "Password" : "Senha")
                    color: failFlash.running ? s.failColor : s.d && s.d.busy ? Theme.grayLight : Theme.grayMid
                    font.bold: false
                }
                // the typing: round dots for a secret, the text itself otherwise
                Row {
                    anchors { left: parent.left; leftMargin: 15; verticalCenter: parent.verticalCenter }
                    visible: s.d !== null && s.d.masked && s.d.text !== ""
                    spacing: 7
                    Repeater {
                        model: s.d ? Math.min(s.d.text.length, 28) : 0
                        delegate: Rectangle {
                            width: 8; height: 8; radius: 4
                            color: Theme.foreground
                            scale: 0.4
                            Component.onCompleted: scale = 1
                            Behavior on scale { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
                        }
                    }
                }
                Txt {
                    anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    visible: s.d !== null && !s.d.masked && s.d.text !== ""
                    text: s.d ? s.d.text : ""
                    color: Theme.white
                    font.bold: false
                }
            }

            // polkit / PAM's extra lines (errors in the alert colour)
            Txt {
                width: parent.width
                visible: s.d !== null && s.d.note !== ""
                text: s.d ? s.d.note : ""
                textFormat: Text.PlainText   // polkit / PAM text: never read as markup
                color: s.d && s.d.noteError ? s.failColor : Theme.grayMid
                font.pixelSize: Theme.small; font.bold: false
                wrapMode: Text.Wrap; elide: Text.ElideNone
            }

            // ── actions ──
            Item {
                width: parent.width; height: 34
                Row {
                    anchors.right: parent.right
                    spacing: 8
                    Btn { text: s.en ? "Cancel" : "Cancelar"; onActivated: s.d.cancel() }
                    Rectangle {
                        id: go
                        readonly property bool ready: s.d !== null && s.d.waiting && s.d.text !== ""
                        width: goLabel.implicitWidth + 28; height: 30
                        radius: Theme.radius
                        color: goMouse.pressed ? Theme.grayLight : Theme.foreground
                        opacity: ready ? 1 : 0.4
                        Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }
                        Text {
                            textFormat: Text.PlainText
                            id: goLabel
                            anchors.centerIn: parent
                            text: s.en ? "Authenticate" : "Autenticar"
                            color: Theme.onForeground
                            font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                        }
                        MouseArea { id: goMouse; anchors.fill: parent; enabled: go.ready; cursorShape: Qt.PointingHandCursor; onClicked: s.d.submit() }
                    }
                }
            }
        }
    }
}
