import QtQuick
import qs.config

// A thin level bar: a hairline track with the value filled in the accent,
// grey while off. The fill trails the value, so changes sweep.
Item {
    id: root

    property real value: 0
    property bool off: false
    property color fill: Theme.accent

    property real shown: Math.max(0, Math.min(1, value))
    Behavior on shown { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    implicitWidth: 100
    implicitHeight: 3

    Rectangle { anchors.fill: parent; color: Theme.hair }
    Rectangle {
        width: parent.width * root.shown
        height: parent.height
        color: root.off ? Theme.inkFaint : root.fill
    }
}
