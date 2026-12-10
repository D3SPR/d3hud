import QtQuick
import qs.config
import qs.components
import qs.services

// Track change: square art, the title and artist, and a block-character
// equaliser stepping like a TUI redraw.
IslandView {
    id: root

    property var t: null
    implicitWidth: 400
    implicitHeight: 64

    Connections {
        target: Shell
        function onToastChanged() { if (Shell.toast && Shell.toast.kind === "media") root.t = Shell.toast; }
    }

    Rectangle {
        id: art
        x: 12; anchors.verticalCenter: parent.verticalCenter
        width: 38; height: 38
        color: "transparent"
        border.width: 1; border.color: Theme.inkFaint
        Image {
            anchors.fill: parent; anchors.margins: 1
            source: root.t ? root.t.art : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }
    Text {
        id: title
        anchors.left: art.right; anchors.leftMargin: 12
        anchors.right: eq.left; anchors.rightMargin: 12
        y: 12
        elide: Text.ElideRight
        text: root.t ? root.t.title : ""
        color: Theme.ink
        font.family: Theme.mono; font.pixelSize: Theme.sizeText; font.weight: Font.Bold
    }
    Text {
        anchors.left: title.left; anchors.right: title.right
        anchors.top: title.bottom; anchors.topMargin: 2
        elide: Text.ElideRight
        text: root.t ? root.t.artist : ""
        color: Theme.inkDim
        font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
    }

    property int frame: 0
    Timer { interval: 160; repeat: true; running: root.active; onTriggered: root.frame++ }
    readonly property var frames: ["▂▅▃▆", "▅▃▆▂", "▃▆▂▅", "▆▂▅▃", "▄▇▃▅", "▂▄▆▃"]
    Text {
        id: eq
        anchors.right: parent.right; anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        text: root.frames[root.frame % root.frames.length]
        color: Theme.accent
        font.family: Theme.mono; font.pixelSize: Theme.sizeText
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Shell.toggleHud() }
}
