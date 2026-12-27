import QtQuick
import "../core"
import "../dash/dash.js" as Dash

// Lock screen of the default theme on the monitors other than the main one (which shows lock/LockPanel.qml): the time
// and the date over the desktop, which the frame, lock/LockContent.qml, takes out of focus.
// Motion: it rises into place once the background has started to blur and leaves faster on unlock.
Item {
    id: skin
    required property Item frame
    readonly property date now: frame.now
    readonly property string lang: frame.lang

    property real t: 0
    Component.onCompleted: rise.start()
    SequentialAnimation {
        id: rise
        PauseAnimation { duration: Theme.dur(90) }
        NumberAnimation { target: skin; property: "t"; to: 1; duration: Theme.dur(420); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut }
    }
    NumberAnimation { id: fall; target: skin; property: "t"; to: 0; duration: Theme.dur(180); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeIn }
    Connections { target: skin.frame.auth; function onLeavingChanged() { if (skin.frame.auth.leaving) { rise.stop(); fall.start() } } }

    Column {
        id: stack
        anchors.horizontalCenter: parent.horizontalCenter
        y: (parent.height - height) / 2 + (1 - skin.t) * 22
        opacity: skin.t
        spacing: 0

        Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            text: skin.frame.hours + ":" + skin.frame.minutes
            color: Theme.white
            font.family: Theme.fontSans; font.pixelSize: 172; font.weight: Font.Light
            font.letterSpacing: -6
            font.features: ({ "tnum": 1 })
            Text {
                anchors { left: parent.right; leftMargin: 16; baseline: parent.baseline }
                textFormat: Text.PlainText; text: skin.frame.half; color: Theme.grayLight
                font.family: Theme.font; font.pixelSize: 30
            }
        }
        Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 2
            text: Dash.dateLine(skin.now, skin.lang)
            color: Theme.grayLight
            font.family: Theme.font; font.pixelSize: 17
            font.letterSpacing: 0.4
        }
    }
}
