import QtQuick
import qs.config
import qs.components
import qs.services

IslandView {
    id: root

    property var t: null
    implicitWidth: Math.max(160, row.implicitWidth + 40)
    implicitHeight: 42

    Connections {
        target: Shell
        function onToastChanged() { if (Shell.toast && Shell.toast.kind === "info") root.t = Shell.toast; }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 10
        Icon { icon: root.t ? root.t.icon : ""; size: 17; color: Theme.ink; anchors.verticalCenter: parent.verticalCenter }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.t ? root.t.text : ""
            color: Theme.ink
            font.family: Theme.mono; font.pixelSize: Theme.sizeText
        }
    }
}
