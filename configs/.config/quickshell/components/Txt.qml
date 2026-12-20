import QtQuick
import "../core"

// Text is shown as it is: titles, device names and messages come from other programs, and without a textFormat Qt
// reads "<img src=http...>" in them as HTML and fetches it. Styled text is asked for where it is used
// (notification bodies, filtered by Notifs.safeBody).
Text {
    textFormat: Text.PlainText
    color: Theme.grayLight
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
    font.bold: true
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
}
