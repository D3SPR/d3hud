import QtQuick
import qs.config

// An inverted label for a live state (caf, rec, dnd, root): an accent block
// with dark text. Off, just an outline.
Rectangle {
    id: root

    property string text
    property bool on: true
    property int size: Theme.sizeLabel
    property color fill: Theme.accent

    implicitWidth: label.implicitWidth + 12
    implicitHeight: size + 8
    color: on ? fill : "transparent"
    border.width: on ? 0 : 1
    border.color: Theme.inkFaint

    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.on ? Theme.accentInk : Theme.inkDim
        font.family: Theme.mono; font.pixelSize: root.size; font.weight: Font.Bold
    }
}
