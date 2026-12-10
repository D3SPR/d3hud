pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// Captive portals. NetworkManager's connectivity check reports Portal when a
// network wants a sign-in first; the first time it does on a connection, open
// the login page (portal-login), then recheck every few seconds so the moment
// it passes is noticed and the page closes itself.
Singleton {
    id: root

    readonly property bool active: Networking.connectivity === NetworkConnectivity.Portal
    readonly property var _wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property string network: {
        const n = _wifi ? _wifi.networks.values.find(n => n.connected) ?? null : null;
        return n ? n.name : "this network";
    }

    signal needsSignIn
    signal signedIn

    property bool _handled: false   // opened once for this portal; closing it shouldn't reopen it

    function open() { login.running = true; }

    onActiveChanged: {
        if (active && !_handled) {
            _handled = true;
            open();
            needsSignIn();
        }
    }

    Connections {
        target: Networking
        function onConnectivityChanged() {
            const c = Networking.connectivity;
            if (!root._handled || (c !== NetworkConnectivity.Full && c !== NetworkConnectivity.None)) return;
            // Through (or the network's gone): leave the portal's "you're
            // connected" page up for a moment, then close it.
            root._handled = false;
            if (c === NetworkConnectivity.Full) root.signedIn();
            if (login.running) closer.restart();
        }
    }

    // recheck every 5s while a portal is up (NetworkManager's own interval is 5 min)
    Timer {
        interval: 5000
        repeat: true
        running: root.active
        onTriggered: Networking.checkConnectivity()
    }

    Timer {
        id: closer
        interval: 3000
        onTriggered: login.running = false
    }

    Process {
        id: login
        command: [Quickshell.env("HOME") + "/.local/bin/portal-login"]
    }
}
