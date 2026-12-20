import QtQuick
import "../core"

// Dot-matrix numbers / headings (Doto) for the Nothing theme; display sizes only (>= ~18 px). Without the
// theme (or the font) it is the shell's usual text. Doto is a variable font: its dots follow the LED shape of
// Settings > Themes > Nothing (ROND axis: square = 0, circle / rounded = 100), like every other LED.
Text {
    textFormat: Text.PlainText
    color: Theme.white
    font.family: Theme.fontDot
    font.pixelSize: 28
    font.weight: Nothing.hasDot && Theme.nothing ? Font.Black : Font.Bold
    font.variableAxes: ({ "ROND": Nothing.ledShape === "square" ? 0 : 100 })
    verticalAlignment: Text.AlignVCenter
}
