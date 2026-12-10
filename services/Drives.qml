pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Removable storage: optical drives (always listed while plugged in, disc or
// not) and the filesystems on removable / hotplug disks. Read from lsblk,
// refreshed on udev block events and after every action. Mount, unmount and
// power-off go through udisks; discs eject with util-linux eject (the seat
// user has an ACL on /dev/sr*), unmounting through udisks first.
Singleton {
    id: root

    // [{ key, path, disk, optical, hasMedia, name, size, fstype, mount }]
    property var drives: []
    property string busy: ""            // path being worked on

    function refresh() { if (!lsblk.running) lsblk.running = true; }

    function _name(n, parent) {
        return n.label || (parent && parent.model) || n.model || n.name;
    }
    function _parse(text) {
        let tree;
        try { tree = JSON.parse(text).blockdevices || []; } catch (e) { return; }
        const out = [];
        for (const d of tree) {
            if (d.type === "rom") {
                const mount = (d.mountpoints || []).find(m => m) || "";
                out.push({ key: d.path, path: d.path, disk: d.path, optical: true,
                           hasMedia: !!d.fstype || d.size !== "0B",
                           name: d.fstype ? (d.label || "disc") : (d.model || "disc drive"),
                           size: d.fstype ? d.size : "", fstype: d.fstype || "", mount: mount });
                continue;
            }
            if (d.type !== "disk" || !(d.rm || d.hotplug) || d.name.startsWith("zram") || d.name.startsWith("loop")) continue;
            const parts = (d.children || []).filter(p => p.fstype && p.fstype !== "swap");
            const vols = parts.length ? parts : (d.fstype ? [d] : []);
            for (const p of vols) {
                out.push({ key: p.path, path: p.path, disk: d.path, optical: false, hasMedia: true,
                           name: _name(p, d), size: p.size, fstype: p.fstype || "",
                           mount: (p.mountpoints || []).find(m => m) || "" });
            }
        }
        drives = out;
    }

    function _run(path, cmd, ok) {
        busy = path;
        const j = job.createObject(root, { command: ["sh", "-c", cmd], ok: ok || "" });
        j.running = true;
    }
    function _q(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }

    function mount(d) { _run(d.path, "udisksctl mount --no-user-interaction -b " + _q(d.path), "Mounted " + d.name); }
    function unmount(d) { _run(d.path, "udisksctl unmount --no-user-interaction -b " + _q(d.path), "Unmounted " + d.name); }
    function open(d) { if (d.mount) Shell.spawn(["xdg-open", d.mount]); }
    // Optical: unmount if needed, then eject the tray / slot. Anything else:
    // unmount every mounted volume on the disk and power it off, so it's safe
    // to pull.
    function eject(d) {
        if (d.optical) {
            _run(d.path, (d.mount ? "udisksctl unmount --no-user-interaction -b " + _q(d.path) + " && " : "") + "eject " + _q(d.path),
                 d.hasMedia ? "Ejected " + d.name : "");
            return;
        }
        const siblings = drives.filter(x => x.disk === d.disk && x.mount);
        const cmd = siblings.map(x => "udisksctl unmount --no-user-interaction -b " + _q(x.path) + " && ").join("")
            + "udisksctl power-off --no-user-interaction -b " + _q(d.disk);
        _run(d.path, cmd, "Safe to remove " + d.name);
    }

    Component {
        id: job
        Process {
            property string ok
            stderr: StdioCollector { id: errs }
            onExited: code => {
                root.busy = "";
                if (code === 0 && ok) Shell.show({ kind: "info", icon: "⏏", text: ok, ms: 2200 });
                else if (code !== 0) Shell.show({ kind: "info", icon: "⏏", text: (errs.text.trim().split("\n").pop() || "failed").slice(0, 80), ms: 4000 });
                root.refresh();
                destroy();
            }
        }
    }

    Process {
        id: lsblk
        command: ["lsblk", "-J", "-o", "NAME,PATH,TYPE,RM,HOTPLUG,MOUNTPOINTS,LABEL,SIZE,MODEL,FSTYPE"]
        stdout: StdioCollector { onStreamFinished: root._parse(text) }
    }

    // udev says when media or disks come and go; mounts are refreshed by
    // whoever changes them (here) or when the HUD opens
    Process {
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=block"]
        stdout: SplitParser { onRead: settle.restart() }
    }
    Timer { id: settle; interval: 600; onTriggered: root.refresh() }

    Component.onCompleted: refresh()
}
