import QtQuick
import "../core"

// Txt for the bar's modules: its default colour follows the bar background (core/BarTheme.qml); its weight is the
// theme's (default theme: SemiBold, so the larger clock leads; Nothing: Bold, as it always was).
Txt { color: BarTheme.grayLight; font.weight: Theme.barTextWeight }
