pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string _dir: Quickshell.env("HOME") + "/.local/state/d3hud"

    property bool on: false
    property bool _restored: false

    function toggle() {
        on = !on;
    }

    function _restore() {
        let v = false;
        try {
            v = JSON.parse(store.text()).caffeine === true;
        } catch (e) {}
        on = v;
        _restored = true;
    }

    onOnChanged: {
        if (root._restored)
            store.setText('{"caffeine": ' + (root.on ? "true" : "false") + "}");
    }

    Component.onCompleted: _restore()

    Process {
        command: ["mkdir", "-p", root._dir]
        running: true
    }

    FileView {
        id: store
        path: root._dir + "/caffeine.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }
}
