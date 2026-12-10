pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// niri's windows, kept current from its event stream. Connects when first
// used.
Singleton {
    id: root

    property var windows: []
    property var workspaces: []

    readonly property var focused: windows.find(w => w.is_focused) ?? null
    readonly property int workspaceId: (workspaces.find(w => w.is_focused) ?? { id: -1 }).id
    readonly property var here: windows.filter(w => w.workspace_id === workspaceId)

    // [{ col, width, windows }] left to right
    readonly property var columns: {
        const by = {};
        for (const w of here) {
            const p = w.layout.pos_in_scrolling_layout;
            if (!p) continue;
            if (!by[p[0]]) by[p[0]] = { col: p[0], width: 0, windows: [] };
            by[p[0]].windows.push(w);
            by[p[0]].width = Math.max(by[p[0]].width, w.layout.tile_size[0]);
        }
        const cs = Object.keys(by).map(k => by[k]).sort((a, b) => a.col - b.col);
        for (const c of cs) c.windows.sort((a, b) => a.layout.pos_in_scrolling_layout[1] - b.layout.pos_in_scrolling_layout[1]);
        return cs;
    }
    readonly property var floating: here.filter(w => !w.layout.pos_in_scrolling_layout)

    function focusWindow(id) { Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(id)]); }
    function overview() { Quickshell.execDetached(["niri", "msg", "action", "toggle-overview"]); }

    function _event(line) {
        let e;
        try { e = JSON.parse(line); } catch (err) { return; }
        if (e.WindowsChanged) windows = e.WindowsChanged.windows;
        else if (e.WindowOpenedOrChanged) {
            const w = e.WindowOpenedOrChanged.window;
            windows = windows.filter(x => x.id !== w.id).map(x => w.is_focused && x.is_focused ? Object.assign({}, x, { is_focused: false }) : x).concat([w]);
        } else if (e.WindowClosed) windows = windows.filter(x => x.id !== e.WindowClosed.id);
        else if (e.WindowFocusChanged) {
            const id = e.WindowFocusChanged.id;
            windows = windows.map(x => x.is_focused === (x.id === id) ? x : Object.assign({}, x, { is_focused: x.id === id }));
        } else if (e.WindowLayoutsChanged) {
            const by = {};
            for (const c of e.WindowLayoutsChanged.changes) by[c[0]] = c[1];
            windows = windows.map(x => by[x.id] ? Object.assign({}, x, { layout: by[x.id] }) : x);
        } else if (e.WindowUrgencyChanged) {
            const u = e.WindowUrgencyChanged;
            windows = windows.map(x => x.id === u.id ? Object.assign({}, x, { is_urgent: u.urgent }) : x);
        } else if (e.WorkspacesChanged) workspaces = e.WorkspacesChanged.workspaces;
        else if (e.WorkspaceActivated && e.WorkspaceActivated.focused)
            workspaces = workspaces.map(x => Object.assign({}, x, { is_focused: x.id === e.WorkspaceActivated.id }));
    }

    Socket {
        id: sock
        path: Quickshell.env("NIRI_SOCKET") || ""
        connected: path !== ""
        onConnectionStateChanged: if (connected) { write('"EventStream"\n'); flush(); }
        parser: SplitParser { onRead: line => root._event(line) }
    }
    Timer {
        interval: 3000
        repeat: true
        running: sock.path !== "" && !sock.connected
        onTriggered: sock.connected = true
    }
}
