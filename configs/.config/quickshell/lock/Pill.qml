import QtQuick
import "../core"

// A small rounded label of the panel lock screen: an optional icon and a text. With `action` it is a button
// (hover, a slight press); `on` paints it with the accent.
Rectangle {
    id: pill
    property string icon: ""
    property string text: ""
    property bool action: false
    property bool on: false
    property color accent: Theme.accent
    property color ink: on ? Theme.onAccent : Theme.foreground
    property int size: 12
    property int pad: 14
    property int maxText: 330
    signal activated()

    implicitHeight: 32
    implicitWidth: row.implicitWidth + pad * 2
    property bool settled: false
    Component.onCompleted: Qt.callLater(() => { if (pill) pill.settled = true })
    Behavior on implicitWidth { enabled: pill.settled; NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } }
    onTextChanged: if (settled) reword.restart()
    NumberAnimation { id: reword; target: label; property: "opacity"; from: 0; to: 1; duration: Theme.dur(180); easing.type: Easing.OutCubic }
    radius: height / 2
    color: on ? (ma.containsMouse ? Qt.lighter(accent, 1.06) : accent) : ma.containsMouse ? Palettes.alpha(Palettes.mix(Theme.p.panel, Theme.p.tint, 0.2), 0.9) : Palettes.alpha(Palettes.mix(Theme.p.panel, Theme.p.tint, 0.11), 0.82)
    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    scale: ma.pressed ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: Theme.dur(130); easing.type: Easing.OutCubic } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Text {
            visible: pill.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText; text: pill.icon; color: pill.ink
            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: pill.size + 3
        }
        Text {
            id: label
            visible: pill.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, pill.maxText); elide: Text.ElideRight
            textFormat: Text.PlainText; text: pill.text; color: pill.ink
            font.family: Theme.font; font.pixelSize: pill.size; font.weight: Font.DemiBold
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: pill.action
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.activated()
    }
}
