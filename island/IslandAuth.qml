import QtQuick
import qs.config
import qs.components
import qs.services

// Root password (polkit): a root tag and what's being asked for, then a
// password line. Enter approves, Esc cancels; a wrong password turns the tag
// red and shakes the line.
IslandView {
    id: root

    readonly property var flow: Auth.flow
    readonly property bool asking: flow !== null && flow.isResponseRequired

    implicitWidth: 520
    implicitHeight: 78

    onActiveChanged: {
        input.text = "";
        if (active) input.forceActiveFocus();
    }
    onAskingChanged: if (asking && active) input.forceActiveFocus()

    Connections {
        target: Auth
        function onWrong() { shake.restart(); input.forceActiveFocus(); }
    }

    Column {
        anchors.centerIn: parent
        width: root.implicitWidth - 40
        spacing: 9

        Row {
            width: parent.width
            spacing: 10
            Tag {
                id: tag
                anchors.verticalCenter: parent.verticalCenter
                text: "root"
                fill: Auth.failed ? Theme.danger : Theme.accent
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - tag.width - parent.spacing
                elide: Text.ElideRight
                text: Auth.failed ? "wrong password, try again" : Auth.what
                color: Auth.failed ? Theme.danger : Theme.ink
                font.family: Theme.mono; font.pixelSize: Theme.sizeText
            }
        }

        Item {
            id: line
            width: parent.width
            height: 22
            transform: Translate { id: nudge }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: nudge; property: "x"; to: -8; duration: 40 }
                NumberAnimation { target: nudge; property: "x"; to: 7; duration: 60 }
                NumberAnimation { target: nudge; property: "x"; to: -4; duration: 60 }
                NumberAnimation { target: nudge; property: "x"; to: 0; duration: 50 }
            }

            Text {
                id: caret
                anchors.verticalCenter: parent.verticalCenter
                text: ">"
                color: Theme.accent
                font.family: Theme.mono; font.pixelSize: Theme.sizeText; font.weight: Font.Bold
            }
            TextInput {
                id: input
                anchors.left: caret.right; anchors.leftMargin: 8
                anchors.right: hint.left; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                enabled: root.asking
                echoMode: root.flow && root.flow.responseVisible ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"
                color: Theme.ink
                font.family: Theme.mono; font.pixelSize: Theme.sizeText
                clip: true
                cursorDelegate: Rectangle {
                    width: 9
                    color: Theme.accent
                    SequentialAnimation on opacity {
                        running: input.activeFocus; loops: Animation.Infinite
                        PauseAnimation { duration: 530 }
                        PropertyAction { value: 0 }
                        PauseAnimation { duration: 530 }
                        PropertyAction { value: 1 }
                    }
                }
                Text {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    visible: input.text === ""
                    text: root.asking ? (root.flow.inputPrompt || "password").replace(/:\s*$/, "").toLowerCase() : "checking…"
                    color: Theme.inkFaint
                    font.family: Theme.mono; font.pixelSize: Theme.sizeText
                }
                Keys.onReturnPressed: { Auth.submit(text); text = ""; }
                Keys.onEnterPressed: { Auth.submit(text); text = ""; }
                Keys.onEscapePressed: { text = ""; Auth.cancel(); }
            }
            Text {
                id: hint
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "enter approve · esc cancel"
                color: Theme.inkDim
                font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
            }
        }
    }
}
