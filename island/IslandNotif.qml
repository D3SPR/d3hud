import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.config
import qs.components
import qs.services

// A notification: the app and when, the summary in bold, and up to two lines
// of body. An urgent one gets a red "urgent" tag.
IslandView {
    id: root

    property var t: null
    readonly property var e: t ? t.entry : null
    readonly property string art: {
        if (!e) return "";
        if (e.image) return e.image;
        if (e.appIcon) return e.appIcon.startsWith("/") || e.appIcon.startsWith("file:") ? e.appIcon : Quickshell.iconPath(e.appIcon, true);
        return "";
    }

    implicitWidth: 480
    implicitHeight: Math.max(72, body.visible ? body.y + body.height + 16 : title.y + title.height + 16)

    Connections {
        target: Shell
        function onToastChanged() { if (Shell.toast && Shell.toast.kind === "notif") root.t = Shell.toast; }
    }

    Item {
        id: icon
        x: 18; y: 18
        width: 32; height: 32
        IconImage { anchors.fill: parent; source: root.art; visible: root.art !== "" }
        Icon { anchors.centerIn: parent; icon: Icons.bell; size: 20; color: Theme.inkDim; visible: root.art === "" }
    }

    Row {
        id: app
        x: icon.x + icon.width + 14; y: 15
        spacing: 10
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.implicitWidth - app.x - 100)
            elide: Text.ElideRight
            text: root.e ? (root.e.appName || "notice").toLowerCase() + " · now" : ""
            color: Theme.inkDim
            font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
        }
        Tag {
            visible: root.e !== null && root.e.urgency === 2
            anchors.verticalCenter: parent.verticalCenter
            text: "urgent"
            fill: Theme.danger
        }
    }
    Text {
        id: title
        x: app.x
        anchors.top: app.bottom; anchors.topMargin: 3
        width: root.implicitWidth - x - 20
        elide: Text.ElideRight
        text: root.e ? root.e.summary : ""
        color: Theme.ink
        font.family: Theme.mono; font.pixelSize: Theme.sizeText; font.weight: Font.Bold
    }
    Text {
        id: body
        x: title.x
        anchors.top: title.bottom; anchors.topMargin: 3
        width: title.width
        text: root.e ? root.e.body : ""
        visible: text !== ""
        color: Theme.inkDim
        font.family: Theme.mono; font.pixelSize: Theme.sizeText
        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
        textFormat: Text.PlainText
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: e => {
            if (root.e && e.button === Qt.LeftButton) {
                const def = root.e.actions.find(a => a.identifier === "default");
                if (def) Notifs.invoke(root.e.key, "default");
            }
            Shell.dismissToast();
        }
    }
}
