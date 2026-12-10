import QtQuick
import Quickshell.Bluetooth
import Quickshell.Networking
import qs.config
import qs.services

// Bottom right: the network over a line saying what's on (wi-fi, how many
// Bluetooth devices). Entered: a popup with toggles and every network and
// device to connect to; an unknown secured network asks for a password.
Zone {
    id: root

    tag: "7"
    title: "link"
    hints: asking ? [["enter", "join"], ["esc", "cancel"]] : [["↑ ↓", "select"], ["enter", "connect / toggle"]]
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    readonly property var dev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var net: dev ? dev.networks.values.find(n => n.connected) ?? null : null
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btOn: adapter ? adapter.enabled : false
    readonly property var btConnected: adapter ? adapter.devices.values.filter(d => d.connected) : []
    property var asking: null

    // scan only while someone's looking at the full list
    onEnteredChanged: {
        if (dev) dev.scannerEnabled = entered;
        if (adapter) adapter.discovering = entered && btOn;
        if (!entered) asking = null;
    }

    function join(m) {
        if (m.connected) { m.disconnect(); return; }
        if (!m.known && m.security !== WifiSecurityType.Open && m.security !== WifiSecurityType.Owe) { asking = m; psk.text = ""; psk.forceActiveFocus(); return; }
        m.connect();
    }
    function pairOrConnect(d) {
        if (d.connected) d.disconnect();
        else if (!d.paired) d.pair();
        else d.connect();
    }

    function key(e) { return asking ? false : list.key(e); }

    Item {
        id: row
        implicitWidth: Math.max(netName.width, sub.implicitWidth)
        implicitHeight: netName.implicitHeight + 2 + sub.implicitHeight
        Text {
            id: netName
            anchors.right: parent.right
            width: Math.min(implicitWidth, 260); elide: Text.ElideRight
            text: !Networking.wifiEnabled ? "wi-fi off" : root.net ? root.net.name + (Portal.active ? " · sign in" : "") : "offline"
            color: root.net ? Theme.ink : Theme.inkDim
            font.family: Theme.mono; font.pixelSize: Theme.sizeText
        }
        Text {
            id: sub
            anchors.right: parent.right
            anchors.top: netName.bottom; anchors.topMargin: 2
            text: (root.net ? "wi-fi " + Math.round((root.net.signalStrength ?? 0) * 100) + "%" : "wi-fi") + " · " + (!root.btOn ? "bt off" : "bt " + root.btConnected.length)
            color: Theme.inkDim
            font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
        }
    }

    Pop {
        parent: root.overlay
        anchors.right: parent ? parent.right : undefined
        anchors.bottom: parent ? parent.bottom : undefined
        anchors.rightMargin: root.overlay ? root.overlay.bandS + 18 : 0
        anchors.bottomMargin: root.overlay ? root.overlay.bandT + 18 : 0
        width: 420
        title: "link"
        open: root.entered
        from: 2

        Column {
            width: parent.width
            spacing: 10

            ItemList {
                id: list
                width: parent.width
                active: root.asking === null
                items: {
                    const out = [{ head: true, label: "wi-fi", value: Networking.wifiEnabled ? "on" : "off", lit: Networking.wifiEnabled,
                                   enter: () => Networking.wifiEnabled = !Networking.wifiEnabled }];
                    if (Networking.wifiEnabled && root.dev)
                        root.dev.networks.values.slice().sort((a, b) => (b.connected - a.connected) || (b.signalStrength - a.signalStrength)).slice(0, 6)
                            .forEach(n => out.push({ label: n.name, value: n.connected ? "connected" : n.known ? "saved" : "", lit: n.connected, enter: () => root.join(n) }));
                    if (Portal.active)
                        out.splice(2, 0, { label: "sign in to network", value: "portal", lit: false, enter: () => Portal.open() });
                    out.push({ head: true, label: "bluetooth", value: root.btOn ? "on" : "off", lit: root.btOn,
                               enter: () => { if (root.adapter) root.adapter.enabled = !root.adapter.enabled; } });
                    if (root.btOn && root.adapter)
                        root.adapter.devices.values.filter(d => d.name).sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired)).slice(0, 4)
                            .forEach(d => out.push({ label: d.name, value: d.connected ? (d.batteryAvailable ? Math.round(d.battery * 100) + "%" : "connected") : d.paired ? "paired" : "pair", lit: d.connected, enter: () => root.pairOrConnect(d) }));
                    return out;
                }
            }

            Rectangle {
                visible: root.asking !== null
                width: parent.width; height: 34
                color: "transparent"
                border.width: 1; border.color: Theme.accent
                Text {
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    visible: psk.text === ""
                    text: "password for " + (root.asking ? root.asking.name : "")
                    color: Theme.inkDim
                    font.family: Theme.mono; font.pixelSize: Theme.sizeLabel
                }
                TextInput {
                    id: psk
                    anchors.fill: parent; anchors.leftMargin: 12
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    color: Theme.ink
                    cursorDelegate: Rectangle { width: 9; color: Theme.accent }
                    font.family: Theme.mono; font.pixelSize: Theme.sizeText
                    onAccepted: { root.asking.connectWithPsk(text); root.asking = null; text = ""; }
                    Keys.onEscapePressed: { root.asking = null; text = ""; }
                }
            }
        }
    }
}
