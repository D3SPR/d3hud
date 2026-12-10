import QtQuick
import qs.config
import qs.components
import qs.services

// Read-only, at the foot of the right side: CPU, memory, and a GPU only
// while it's awake, each a name, a value and a grey line bar (amber when hot).
Zone {
    id: root

    tag: "5"
    title: "machine"
    enterable: false
    implicitHeight: col.implicitHeight

    component Stat: Column {
        id: stat
        property string name
        property string value
        property real level
        readonly property bool hot: level > 0.85
        width: parent ? parent.width : 0
        spacing: 6
        Item {
            width: parent.width
            height: val.implicitHeight
            Text {
                anchors.baseline: val.baseline
                width: parent.width - val.implicitWidth - 12
                elide: Text.ElideRight
                text: stat.name
                color: Theme.inkDim
                font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
            }
            Text {
                id: val
                anchors.right: parent.right
                text: stat.value
                color: stat.hot ? Theme.warn : Theme.ink
                font.family: Theme.mono; font.pixelSize: Theme.sizeText
            }
        }
        Bar {
            width: parent.width
            value: stat.level
            fill: stat.hot ? Theme.warn : Theme.inkDim
        }
    }

    Column {
        id: col
        width: parent.width
        spacing: 16

        Stat { name: "cpu"; value: Math.round(Metrics.cpu * 100) + "%"; level: Metrics.cpu }
        Stat { name: "memory"; value: Metrics.memUsedGb.toFixed(1) + "G"; level: Metrics.mem }
        Repeater {
            model: Metrics.gpus.filter(g => !g.asleep)
            Stat {
                required property var modelData
                name: modelData.name
                value: Math.round(modelData.util * 100) + "%"
                level: modelData.util
            }
        }
    }
}
