import QtQuick
import qs.config
import qs.components
import qs.services

// Hangs under the root password prompt: the reason ask-root handed over, and
// the command line actually waiting. With no reason, it's drawn red.
Item {
    id: root

    property bool open: false
    readonly property bool hasReason: Auth.reason !== ""

    width: 520
    height: body.implicitHeight + 36
    visible: opacity > 0.01
    opacity: open ? 1 : 0
    Behavior on opacity {
        SequentialAnimation {
            PauseAnimation { duration: root.open ? 160 : 0 }
            NumberAnimation { duration: Theme.fast }
        }
    }
    transform: Translate {
        property real d: root.open ? 0 : -10
        Behavior on d { NumberAnimation { duration: Theme.base; easing.type: Easing.OutCubic } }
        y: d
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.windowRadius
        color: Theme.frame
        border.width: 1
        border.color: root.hasReason ? Theme.inkFaint : Theme.danger
    }
    Tag {
        x: 22; y: -height / 2
        text: "why"
        fill: root.hasReason ? Theme.accent : Theme.danger
    }

    Column {
        id: body
        x: 20; y: 24
        width: parent.width - 40
        spacing: 8

        Text {
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            text: root.hasReason ? Auth.reason : "no reason given - if you didn't start this, press esc"
            color: root.hasReason ? Theme.ink : Theme.danger
            font.family: Theme.mono; font.pixelSize: Theme.sizeText
        }
        Text {
            width: parent.width
            visible: Auth.command !== ""
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
            text: "$ " + Auth.command
            color: Theme.inkDim
            font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
        }
    }
}
