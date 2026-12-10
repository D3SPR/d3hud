import QtQuick
import qs.config

// Base for island states: centred in the pill, fades in after the pill has
// started morphing so content never pops in at the wrong size.
Item {
    property bool active: false

    anchors.centerIn: parent
    width: implicitWidth
    height: implicitHeight
    opacity: active ? 1 : 0
    visible: opacity > 0
    enabled: active
    scale: active ? 1 : 0.94

    Behavior on opacity {
        SequentialAnimation {
            PauseAnimation { duration: active ? 90 : 0 }
            NumberAnimation { duration: Theme.fast }
        }
    }
    Behavior on scale { NumberAnimation { duration: Theme.base; easing.type: Easing.OutCubic } }
}
