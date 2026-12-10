import QtQuick
import qs.config
import qs.components
import qs.services

// Removable drives, at the foot of the left side. Only there while something
// is plugged in. A disc spins while it's mounted; each drive is its name over
// what's on it. Entered: a popup to eject discs, and open, mount or safely
// remove everything else (backspace).
Zone {
    id: root

    tag: "8"
    title: "drives"
    hints: [["↑ ↓", "select"], ["enter", primaryName(Drives.drives[list.cur])], ["⌫", "eject"]]
    implicitHeight: col.implicitHeight

    // enter ejects a disc, and opens (or mounts) anything else; backspace
    // safely removes either
    function primaryName(d) {
        if (!d) return "open";
        if (d.optical) return "eject";
        return d.mount ? "open" : "mount";
    }
    function primary(d) {
        if (d.optical) Drives.eject(d);
        else if (d.mount) Drives.open(d);
        else Drives.mount(d);
    }

    function key(e) { return list.key(e); }

    // a disc that turns, stepped like a TUI spinner
    property int frame: 0
    Timer { interval: 220; repeat: true; running: root.visible && root.opacity > 0 && Drives.drives.some(d => d.optical && d.mount); onTriggered: root.frame++ }

    Column {
        id: col
        width: parent.width
        spacing: 14
        Repeater {
            model: Drives.drives.slice(0, 3)
            Column {
                required property var modelData
                width: col.width
                spacing: 2
                Row {
                    spacing: 7
                    Text {
                        text: modelData.optical ? (modelData.mount ? "◐◓◑◒"[root.frame % 4] : modelData.hasMedia ? "●" : "○") : "▪"
                        color: Theme.ink
                        font.family: Theme.mono; font.pixelSize: Theme.sizeText
                    }
                    Text {
                        width: col.width - 20; elide: Text.ElideRight
                        text: modelData.name
                        color: Drives.busy === modelData.path ? Theme.inkDim : Theme.ink
                        font.family: Theme.mono; font.pixelSize: Theme.sizeText
                    }
                }
                Text {
                    x: 20
                    width: col.width - 20; elide: Text.ElideRight
                    text: Drives.busy === modelData.path ? "working…" : [modelData.fstype, modelData.size, modelData.mount ? "mounted" : modelData.hasMedia ? "" : "empty"].filter(s => s).join(" · ")
                    color: Theme.inkDim
                    font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
                }
            }
        }
    }

    Pop {
        parent: root.overlay
        anchors.left: parent ? parent.left : undefined
        anchors.bottom: parent ? parent.bottom : undefined
        anchors.leftMargin: root.overlay ? root.overlay.bandS + 18 : 0
        anchors.bottomMargin: root.overlay ? root.overlay.bandT + 18 : 0
        width: 420
        title: "drives"
        open: root.entered
        from: 2
        ItemList {
            id: list
            width: parent.width
            items: Drives.drives.map(d => ({
                label: d.name + (d.size ? "  " + d.size : ""),
                value: Drives.busy === d.path ? "…" : root.primaryName(d),
                lit: !!d.mount,
                enter: () => root.primary(d),
                del: () => Drives.eject(d)
            }))
        }
        Text {
            visible: Drives.drives.length === 0
            text: "nothing plugged in"
            color: Theme.inkDim
            font.family: Theme.mono; font.pixelSize: Theme.sizeText
        }
    }
}
