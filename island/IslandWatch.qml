import QtQuick
import qs.config
import qs.components
import qs.services

// The stopwatch, as the HUD shows it: a dot (accent and blinking while it
// counts, grey while paused) and the time.
// Click opens the HUD, right-click starts or pauses.
IslandView {
    id: root

    implicitWidth: row.implicitWidth + 28
    implicitHeight: 38

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 10
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "●"
            color: Stopwatch.running ? Theme.accent : Theme.inkFaint
            font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
            SequentialAnimation on opacity {
                running: Stopwatch.running; loops: Animation.Infinite; alwaysRunToEnd: true
                PauseAnimation { duration: 700 }
                NumberAnimation { to: 0.2; duration: 500; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Stopwatch.format(Stopwatch.elapsed, false)
            color: Stopwatch.running ? Theme.ink : Theme.inkDim
            font.family: Theme.mono; font.pixelSize: Theme.sizeText
        }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: e => e.button === Qt.RightButton ? Stopwatch.toggle() : Shell.toggleHud()
    }
}
