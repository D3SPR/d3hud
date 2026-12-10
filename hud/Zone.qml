import QtQuick
import qs.config

// One part of the frame. Focused, four brackets close in on it; entered, the
// rest of the frame dims and the zone's popup (if it has one) opens into the
// window area. Zones slide in from the screen edge they live on.
Item {
    id: root

    property string tag
    property string title
    property bool focused: false
    property bool entered: false
    property bool dimmed: false
    property bool enterable: true
    property var hints: []         // [[key, action], ...] shown while entered
    property real reveal: 1
    property int edge: 0           // 0 top, 1 right, 2 bottom, 3 left
    property Item overlay          // full-screen layer for popups
    default property alias content: inner.data

    signal clicked
    signal hovered

    // Zones override this to handle keys while entered. Return true if used.
    function key(e) { return false; }
    // ...and these for the mouse: a button pressed on the zone (return true
    // if handled, otherwise a left click steps in) and a wheel turn.
    function mouse(button) { return false; }
    function wheel(up) {}

    opacity: reveal * (dimmed ? 0.3 : 1)
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    transform: Translate {
        readonly property real d: (1 - root.reveal) * 18
        x: root.edge === 1 ? d : root.edge === 3 ? -d : 0
        y: root.edge === 0 ? -d : root.edge === 2 ? d : 0
    }

    // brackets: four corners drawn in hairlines, closing in when focused
    Repeater {
        model: 4
        Item {
            required property int index
            readonly property bool isRight: index % 2 === 1
            readonly property bool isBottom: index >= 2
            property real off: root.focused || root.entered ? 8 : 16
            Behavior on off { NumberAnimation { duration: Theme.base; easing.type: Easing.OutBack } }
            opacity: root.focused || root.entered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
            x: isRight ? root.width + off - 8 : -off
            y: isBottom ? root.height + off - 8 : -off
            width: 8; height: 8
            Rectangle { width: 8; height: 1; y: parent.isBottom ? 7 : 0; color: Theme.accent }
            Rectangle { width: 1; height: 8; x: parent.isRight ? 7 : 0; color: Theme.accent }
        }
    }

    // The mouse is the second way in: moving onto a zone focuses it (only on
    // real movement, so a resting pointer never steals focus from the keys),
    // a click steps in unless the zone does something more direct.
    MouseArea {
        anchors.fill: parent
        anchors.margins: -8
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: root.enterable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: root.hovered()
        onClicked: e => { if (!root.mouse(e.button) && e.button === Qt.LeftButton) root.clicked(); }
        onWheel: e => root.wheel(e.angleDelta.y > 0)
    }

    Item {
        id: inner
        anchors.fill: parent
    }
}
