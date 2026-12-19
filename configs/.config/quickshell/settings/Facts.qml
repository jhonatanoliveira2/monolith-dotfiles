import QtQuick
import "../core"
import "../components"

// Label / value pairs in columns (addresses, signal, battery…); pairs with an empty value are left out.
Grid {
    id: facts
    property var items: []               // [[label, value], ...]
    readonly property var shown: items.filter(i => i && i[1] !== undefined && i[1] !== null && String(i[1]) !== "")
    columns: width >= 620 ? 3 : 2
    columnSpacing: 28
    rowSpacing: 8
    Repeater {
        model: facts.shown
        delegate: Column {
            required property var modelData
            width: (facts.width - (facts.columns - 1) * facts.columnSpacing) / facts.columns
            spacing: 1
            Txt { width: parent.width; text: Nothing.active ? String(modelData[0]).toUpperCase() : modelData[0]; color: Theme.grayMid; font.pixelSize: Theme.small; font.bold: false
                  font.family: Nothing.active ? Nothing.fontMono : Theme.font; font.letterSpacing: Nothing.active ? 1 : 0 }
            Txt { width: parent.width; text: String(modelData[1]); color: Theme.foreground; font.bold: false; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone; maximumLineCount: 3 }
        }
    }
}
