import QtQuick
import qs.config

// One value and a small label under it, the way every HUD zone reads at a
// glance. A dot in front of the label marks a live state, and can blink.
Item {
    id: root

    property string value
    property string label
    property color valueColor: Theme.ink
    property color labelColor: Theme.inkDim
    property color dot: "transparent"
    property bool blink: false
    property int valueSize: Theme.sizeValue
    property int align: Qt.AlignHCenter

    implicitWidth: Math.max(v.implicitWidth, l.implicitWidth)
    implicitHeight: v.implicitHeight + 2 + l.implicitHeight

    Text {
        id: v
        width: root.width
        horizontalAlignment: root.align
        elide: Text.ElideRight
        text: root.value
        color: root.valueColor
        font.family: Theme.mono; font.pixelSize: root.valueSize
    }
    Row {
        id: l
        anchors.top: v.bottom; anchors.topMargin: 2
        x: root.align === Qt.AlignLeft ? 0 : root.align === Qt.AlignRight ? root.width - width : (root.width - width) / 2
        spacing: 6
        Text {
            id: mark
            visible: root.dot.a > 0
            text: "●"
            color: root.dot
            font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
            SequentialAnimation on opacity {
                running: root.blink; loops: Animation.Infinite; alwaysRunToEnd: true
                PauseAnimation { duration: 700 }
                NumberAnimation { to: 0.2; duration: 500; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
            }
        }
        Text {
            text: root.label
            color: root.labelColor
            font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
        }
    }
}
