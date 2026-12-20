import QtQuick
import "../core"

// Small label of the dashboard cards: Space Mono in capitals, widely spaced, in the Nothing theme; the shell's
// usual small text otherwise.
Text {
    textFormat: Text.PlainText
    color: Theme.grayMid
    font.family: Theme.font
    font.pixelSize: 11
    font.capitalization: Theme.nothing ? Font.AllUppercase : Font.MixedCase
    font.letterSpacing: Theme.nothing ? 2.6 : 0.4
    elide: Text.ElideRight
}
