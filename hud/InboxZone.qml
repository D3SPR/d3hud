import QtQuick
import qs.config
import qs.components
import qs.services

// Notifications, top of the right side: how many, the latest one, and how
// many more. Entered: a popup with do not disturb, every notification and
// clear all. Backspace dismisses one, shift+backspace clears them all.
Zone {
    id: root

    tag: "4"
    title: "inbox"
    hints: [["↑ ↓", "select"], ["enter", "open"], ["⌫", "dismiss"], ["⇧⌫", "clear all"]]
    implicitHeight: col.implicitHeight

    readonly property var latest: Notifs.history.length ? Notifs.history[0] : null

    function ago(ms) {
        const s = Math.floor((Date.now() - ms) / 1000);
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }
    function open(n) {
        if (n.actions.find(a => a.identifier === "default")) Notifs.invoke(n.key, "default");
        else Notifs.dismiss(n.key);
    }

    function key(e) {
        if ((e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) && (e.modifiers & Qt.ShiftModifier)) { Notifs.clearAll(); return true; }
        return list.key(e);
    }

    Column {
        id: col
        width: parent.width
        spacing: 16

        Row {
            spacing: 10
            Readout {
                align: Qt.AlignLeft
                value: Notifs.history.length
                valueColor: Notifs.history.length ? Theme.ink : Theme.inkFaint
                label: "inbox"
            }
            Tag { visible: Notifs.dnd; y: 6; text: "dnd"; on: false }
        }
        Item {
            visible: root.latest !== null
            width: col.width
            height: note.implicitHeight
            Rectangle { width: 2; height: parent.height; color: root.latest && root.latest.urgency === 2 ? Theme.danger : Theme.hair }
            Column {
                id: note
                x: 10
                width: parent.width - 10
                spacing: 2
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: root.latest ? root.latest.appName.toLowerCase() + " · " + root.ago(root.latest.time) : ""
                    color: Theme.inkDim
                    font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
                }
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                    text: root.latest ? root.latest.summary : ""
                    color: Theme.ink
                    font.family: Theme.mono; font.pixelSize: Theme.sizeText
                }
            }
        }
        Text {
            visible: Notifs.history.length > 1
            text: "+" + (Notifs.history.length - 1) + " more"
            color: Theme.inkDim
            font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
        }
    }

    Pop {
        parent: root.overlay
        anchors.right: parent ? parent.right : undefined
        anchors.top: parent ? parent.top : undefined
        anchors.rightMargin: root.overlay ? root.overlay.bandS + 18 : 0
        anchors.topMargin: root.overlay ? root.overlay.bandT + 18 : 0
        width: 480
        title: "inbox"
        open: root.entered
        from: 1
        Column {
            width: parent.width
            spacing: 8
            ItemList {
                id: list
                width: parent.width
                items: [{ head: true, label: "do not disturb", value: Notifs.dnd ? "on" : "off", lit: Notifs.dnd,
                          enter: () => Notifs.dnd = !Notifs.dnd, left: () => Notifs.dnd = !Notifs.dnd, right: () => Notifs.dnd = !Notifs.dnd }]
                    .concat(Notifs.history.slice(0, 14).map(n => ({
                        label: n.summary, value: n.appName.toLowerCase() + " · " + root.ago(n.time), lit: n.urgency === 2,
                        enter: () => root.open(n), del: () => Notifs.dismiss(n.key)
                    })))
                    .concat(Notifs.history.length ? [{ head: true, label: "clear all", value: Notifs.history.length, enter: () => Notifs.clearAll() }] : [])
            }
            Text {
                x: 12
                visible: Notifs.history.length === 0
                text: "nothing here"
                color: Theme.inkDim
                font.family: Theme.mono; font.pixelSize: Theme.sizeText
            }
        }
    }
}
