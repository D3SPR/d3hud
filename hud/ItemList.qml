import QtQuick
import qs.config

// The list inside a zone's popup. Items: { label, value, lit, dim, head,
// enter(), left(), right(), del() } - all optional except label. A head row is
// a group's switch (wi-fi, bluetooth), drawn as a small dim label. The current
// row gets an accent edge; ‹ › appear when it can be adjusted.
// Keys: up/down select, enter or space run, left/right adjust, backspace or
// delete remove.
Column {
    id: root

    property var items: []
    property int cur: 0
    property bool active: true
    property int rowHeight: 34

    onItemsChanged: cur = Math.max(0, Math.min(cur, items.length - 1))

    function key(e) {
        const it = items[cur];
        if (e.key === Qt.Key_Up) { cur = Math.max(0, cur - 1); return true; }
        if (e.key === Qt.Key_Down) { cur = Math.min(items.length - 1, cur + 1); return true; }
        if (!it) return false;
        if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && it.enter) { it.enter(); return true; }
        if (e.key === Qt.Key_Left && it.left) { it.left(); return true; }
        if (e.key === Qt.Key_Right && it.right) { it.right(); return true; }
        if ((e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) && it.del) { it.del(); return true; }
        return false;
    }

    Repeater {
        model: root.items
        Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool sel: root.active && root.cur === index
            readonly property bool adj: !!(modelData.left || modelData.right)
            readonly property bool head: !!modelData.head
            width: root.width
            height: head ? root.rowHeight - 4 : root.rowHeight

            Rectangle {
                anchors.fill: parent
                visible: row.sel
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
            }
            Rectangle {
                x: 0; y: 5
                width: 3; height: parent.height - 10
                visible: row.sel
                color: Theme.accent
            }
            Text {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * 0.6
                elide: Text.ElideRight
                text: row.modelData.label
                color: row.head || row.modelData.dim ? (row.sel ? Theme.ink : Theme.inkDim) : Theme.ink
                font.family: Theme.mono
                font.pixelSize: row.head ? Theme.sizeLabel : Theme.sizeText
                font.weight: row.sel && !row.head ? Font.Bold : Font.Normal
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width * 0.4)
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                text: row.modelData.value === undefined ? "" : (row.sel && row.adj ? "‹ " + row.modelData.value + " ›" : row.modelData.value)
                color: row.head && row.modelData.lit ? Theme.accent : row.modelData.lit ? Theme.ink : Theme.inkDim
                font.family: Theme.mono
                font.pixelSize: Theme.sizeLabel
                font.weight: row.head && row.modelData.lit ? Font.Bold : Font.Normal
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onEntered: root.cur = row.index
                onClicked: e => {
                    if (e.button === Qt.RightButton) { if (row.modelData.del) row.modelData.del(); }
                    else if (row.modelData.enter) row.modelData.enter();
                }
                onWheel: e => {
                    if (e.angleDelta.y > 0 && row.modelData.right) row.modelData.right();
                    else if (e.angleDelta.y < 0 && row.modelData.left) row.modelData.left();
                }
            }
        }
    }
}
