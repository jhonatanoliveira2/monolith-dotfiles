import QtQuick
import "../core"
import "../services"
import "../components"
import "../capture/shot.js" as Shot

// The bar's recording indicator (services/Capture.qml): only while gpu-screen-recorder runs - started by the
// shell or by hypr/scripts/toggle-gsr.sh - a red dot and the time; a click stops it (as the record binding does).
BarItem {
    id: root
    visible: Capture.recording
    property real now: Date.now()
    Timer { interval: 1000; repeat: true; running: root.visible; triggeredOnStart: true; onTriggered: root.now = Date.now() }
    onClicked: Capture.stopRecording()
    Rectangle {
        width: 8; height: 8
        radius: Theme.nothing ? 4 : 1
        color: Capture.recColor
    }
    BarTxt {
        visible: !Settings.barVertical
        text: Shot.duration((root.now - Capture.recSince) / 1000)
        color: BarTheme.foreground
        font.family: Theme.font
    }
}
