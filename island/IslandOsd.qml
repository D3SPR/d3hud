import QtQuick
import qs.config
import qs.components
import qs.services

// Volume / mic / brightness: the value, then the name over a line bar (grey
// when muted).
IslandView {
    id: root

    property var t: null
    readonly property var names: ({ vol: "volume", mic: "mic", bri: "brightness" })

    implicitWidth: row.implicitWidth + 44
    implicitHeight: 58

    Connections {
        target: Shell
        function onToastChanged() { if (Shell.toast && Shell.toast.kind === "osd") root.t = Shell.toast; }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 16
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 52
            horizontalAlignment: Text.AlignRight
            text: root.t ? (root.t.off ? "off" : Math.round(root.t.value * 100)) : ""
            color: root.t && root.t.off ? Theme.inkDim : Theme.ink
            font.family: Theme.mono; font.pixelSize: Theme.sizeValue
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7
            Text {
                text: root.t ? root.names[root.t.name] || root.t.name : ""
                color: Theme.inkDim
                font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
            }
            Bar {
                width: 200
                value: root.t ? root.t.value : 0
                off: root.t ? root.t.off : false
            }
        }
    }
}
