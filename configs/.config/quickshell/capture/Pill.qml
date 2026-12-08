import QtQuick
import "../core"

// A row of chips or hints on a pill (capture overlay, editor): black with a thin line in the Nothing theme, the
// colour theme's panel with its corner radius otherwise.
Rectangle {
    id: pill
    default property alias content: row.data
    property int pad: 6
    property alias spacing: row.spacing
    implicitWidth: row.implicitWidth + pad * 2
    implicitHeight: 48
    width: implicitWidth
    height: implicitHeight
    radius: Theme.nothing ? height / 2 : Theme.menuRadius
    color: Theme.nothing ? "#000000" : Theme.panelBg
    border.width: 1
    border.color: Theme.nothing ? Nothing.line : Theme.line
    Row {
        id: row
        x: pill.pad
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
    }
}
