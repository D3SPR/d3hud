pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
    id: root

    property var history: []
    property bool dnd: false

    signal arrived(var entry)

    property int _nextKey: 1
    readonly property int _maxHistory: 50

    NotificationServer {
        keepOnReload: true
        actionsSupported: true
        imageSupported: true
        bodySupported: true
        persistenceSupported: true
        onNotification: n => root._add(n)
    }

    function _indexOf(key) {
        return root.history.findIndex(e => e.key === key);
    }

    function _fields(n) {
        const actions = [];
        for (const a of n.actions)
            actions.push({ identifier: a.identifier, text: a.text });
        return {
            id: n.id,
            appName: n.appName,
            summary: n.summary,
            body: n.body,
            appIcon: n.appIcon,
            image: n.image,
            urgency: n.urgency,
            time: Date.now(),
            actions: actions,
            notif: n
        };
    }

    function _patch(key, fields) {
        const i = _indexOf(key);
        if (i < 0)
            return;
        const h = root.history.slice();
        h[i] = Object.assign({}, h[i], fields);
        root.history = h;
    }

    function _add(n) {
        // Untracked notifications are released by the server; keep ours alive.
        n.tracked = true;

        // A replacement with a known id is an update: entry keeps its key and position.
        const existing = root.history.findIndex(e => e.id === n.id);
        const key = existing >= 0 ? root.history[existing].key : root._nextKey++;
        const entry = Object.assign({ key: key }, _fields(n));

        const h = root.history.slice();
        if (existing >= 0) {
            h[existing] = entry;
        } else {
            h.unshift(entry);
        }
        while (h.length > root._maxHistory) {
            const old = h.pop();
            if (old.notif)
                old.notif.tracked = false;
        }
        root.history = h;

        _watch(n, key);
        if (existing < 0)
            root.arrived(entry);
    }

    // Quickshell may update a replaced Notification object in place without emitting
    // notification again, so follow its property changes. Identity checks guard against
    // stale objects from earlier generations.
    function _watch(n, key) {
        const refresh = () => root._refresh(key, n);
        n.summaryChanged.connect(refresh);
        n.bodyChanged.connect(refresh);
        n.appNameChanged.connect(refresh);
        n.appIconChanged.connect(refresh);
        n.imageChanged.connect(refresh);
        n.urgencyChanged.connect(refresh);
        n.actionsChanged.connect(refresh);
        n.closed.connect(reason => root._onClosed(key, n, reason));
    }

    function _refresh(key, n) {
        const i = _indexOf(key);
        if (i < 0 || root.history[i].notif !== n)
            return;
        _patch(key, Object.assign(_fields(n), { key: key }));
    }

    function _onClosed(key, n, reason) {
        const i = _indexOf(key);
        if (i < 0 || root.history[i].notif !== n)
            return;
        _patch(key, { notif: null });
    }

    function dismiss(key) {
        const i = _indexOf(key);
        if (i < 0)
            return;
        const e = root.history[i];
        if (e.notif)
            e.notif.dismiss();
        root.history = root.history.filter(x => x.key !== key);
    }

    function clearAll() {
        for (const e of root.history) {
            if (e.notif)
                e.notif.dismiss();
        }
        root.history = [];
    }

    function invoke(key, identifier) {
        const i = _indexOf(key);
        if (i < 0)
            return;
        const n = root.history[i].notif;
        if (n) {
            for (const a of n.actions) {
                if (a.identifier === identifier) {
                    a.invoke();
                    break;
                }
            }
        }
        dismiss(key);
    }
}
