import QtQuick
import qs.config

// A zone's detail box, opened into the window area while the zone is entered:
// frame-coloured with one hairline, its title in bold on a rule across the
// top. Reparent it to the zone's overlay and anchor it.
Item {
    id: root

    property string title
    property bool open: false
    property int from: 0           // edge it grows out of: 0 top, 1 right, 2 bottom
    default property alias content: body.data

    width: 420
    height: body.y + body.childrenRect.height + 16
    visible: opacity > 0.01
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    transform: Translate {
        property real d: root.open ? 0 : 12
        Behavior on d { NumberAnimation { duration: Theme.base; easing.type: Easing.OutCubic } }
        x: root.from === 1 ? d : 0
        y: root.from === 0 ? -d : root.from === 2 ? d : 0
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.windowRadius
        color: Theme.frame
        border.width: 1
        border.color: Theme.inkFaint
    }
    // swallow clicks so they don't fall through to "close"
    MouseArea { anchors.fill: parent }

    Text {
        id: heading
        x: 24; y: 18
        text: root.title
        color: Theme.ink
        font.family: Theme.mono; font.pixelSize: Theme.sizeText; font.weight: Font.Bold
    }
    Rectangle {
        anchors.left: heading.right; anchors.leftMargin: 12
        anchors.right: parent.right; anchors.rightMargin: 24
        anchors.verticalCenter: heading.verticalCenter
        height: 1
        color: Theme.hair
    }

    Item {
        id: body
        x: 14; y: heading.y + heading.height + 12
        width: root.width - 28
        height: childrenRect.height
    }
}
