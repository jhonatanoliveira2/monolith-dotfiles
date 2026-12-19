import QtQuick
import "../core"

// A bordered block of a Settings page (the current connection, the Bluetooth adapter…): the content
// goes in a padded column. The look follows the theme in one place for every page that uses it.
Rectangle {
    default property alias body: inner.data
    property alias spacing: inner.spacing
    property int pad: 16
    height: inner.implicitHeight + 2 * pad
    radius: Nothing.active ? 18 : Theme.radius + 2
    color: Nothing.active ? Nothing.surface : Theme.tint(0.03)
    border.width: 1; border.color: Nothing.active ? Nothing.line : Theme.line
    Column { id: inner; x: parent.pad; y: parent.pad; width: parent.width - 2 * parent.pad; spacing: 12 }
}
