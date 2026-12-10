pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool active: false

    readonly property real cpu: _cpu
    readonly property real cpuTemp: _cpuTemp
    readonly property real mem: _mem
    readonly property real memUsedGb: _memUsedGb
    readonly property real memTotalGb: _memTotalGb
    readonly property real disk: _disk
    readonly property var gpus: _gpus

    property real _cpu: 0
    property real _cpuTemp: -1
    property real _mem: 0
    property real _memUsedGb: 0
    property real _memTotalGb: 0
    property real _disk: 0
    // GPUs the probe found with a busy counter in sysfs (Intel iGPUs have none).
    property var _gpus: []

    // Hardware paths and GPU names, found once by probe; hwmon indices and card
    // numbers can change. The probe reads sysfs and pci.ids only, so it never
    // wakes a sleeping dGPU. No NVIDIA card, no dGPU row.
    property var _paths: ({})
    property bool _hwFound: false
    property bool _probed: false
    property bool _pendingSample: false
    property var _prevCpu: null
    property real _lastDiskMs: -1e15

    function _q(s) {
        return "'" + s.replace(/'/g, "'\\''") + "'";
    }

    // A pci.ids name cut down to the model: "GA107M [GeForce RTX 3050 Ti Mobile]"
    // gives "RTX 3050 Ti", "Cezanne [Radeon Vega Series / ...]" gives "Vega".
    function _shortName(full, fallback) {
        let n = full || "";
        const m = n.match(/\[([^\]]+)\]/);
        if (m)
            n = m[1];
        n = n.split(" / ")[0].replace(/^(GeForce|Radeon)\s+/, "").replace(/(\s+(Mobile|Laptop GPU|Max-Q|Series))+$/, "").trim();
        return n || fallback;
    }

    function _probe() {
        if (!_probeProc.running)
            _probeProc.running = true;
    }

    function _parse(text) {
        const out = {};
        for (const line of text.split("\n")) {
            const t = line.trim();
            if (t === "")
                continue;
            const sp = t.search(/\s/);
            if (sp < 0)
                out[t] = "";
            else
                out[t.slice(0, sp)] = t.slice(sp).trim();
        }
        return out;
    }

    function _applyProbe(text) {
        const p = _parse(text);
        root._paths = p;
        root._hwFound = !!p.cpu_hwmon;
        root._probed = true;
        if (root._pendingSample) {
            root._pendingSample = false;
            root._sample();
        }
    }

    function _sampleScript(withDisk) {
        const p = root._paths;
        const nv = p.nv + "/power/runtime_status";
        let s = `head -n 1 /proc/stat
grep -E '^(MemTotal|MemAvailable):' /proc/meminfo
`;
        if (p.cpu_hwmon)
            s += `echo "cputemp $(cat ${_q(p.cpu_hwmon + "/temp1_input")} 2>/dev/null)"\n`;
        if (p.igpu)
            s += `echo "igpu_busy $(cat ${_q(p.igpu + "/gpu_busy_percent")} 2>/dev/null)"\n`;
        if (p.igpu_hwmon)
            s += `echo "igpu_temp $(cat ${_q(p.igpu_hwmon + "/temp1_input")} 2>/dev/null)"\n`;
        // nvidia-smi only runs while the dGPU is awake, so sampling never wakes it from D3.
        if (p.nv)
            s += `st=$(cat ${_q(nv)} 2>/dev/null)
echo "nv_status $st"
case "$st" in
  active|unsupported) echo "nv $(timeout 3 nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n 1)" ;;
esac
`;
        if (withDisk)
            s += `echo "disk $(df -B1 --output=used,size / 2>/dev/null | tail -n 1)"\n`;
        return s;
    }

    function _sample() {
        // Hardware paths are needed for the first sample, so wait for the probe.
        if (!_probed) {
            _pendingSample = true;
            return;
        }
        if (_sampler.running)
            return;
        const withDisk = Date.now() - _lastDiskMs >= 30000;
        if (withDisk)
            _lastDiskMs = Date.now();
        _sampler.command = ["sh", "-c", _sampleScript(withDisk)];
        _sampler.running = true;
    }

    function _applySample(text) {
        const o = _parse(text);

        const f = (o.cpu || "").split(/\s+/).map(Number);
        if (f.length >= 8) {
            const total = f.slice(0, 8).reduce((a, b) => a + b, 0);
            const idle = f[3] + f[4];
            if (root._prevCpu) {
                const dt = total - root._prevCpu.total;
                if (dt > 0)
                    root._cpu = 1 - (idle - root._prevCpu.idle) / dt;
            } else {
                root._cpu = 1 - idle / total;
            }
            root._prevCpu = { total: total, idle: idle };
        }

        const ct = parseFloat(o.cputemp);
        root._cpuTemp = Number.isNaN(ct) ? -1 : ct / 1000;

        // /proc/meminfo is in kB; divide by 1048576 for GiB.
        const mt = parseFloat(o["MemTotal:"]);
        const ma = parseFloat(o["MemAvailable:"]);
        if (mt > 0 && ma >= 0) {
            root._mem = 1 - ma / mt;
            root._memTotalGb = mt / 1048576;
            root._memUsedGb = (mt - ma) / 1048576;
        }

        const d = (o.disk || "").split(/\s+/).map(Number);
        if (d.length >= 2 && d[1] > 0)
            root._disk = d[0] / d[1];

        const busy = parseFloat(o.igpu_busy);
        const igt = parseFloat(o.igpu_temp);
        const st = o.nv_status || "";
        const asleep = st === "suspended" || st === "suspending";
        const nvv = (o.nv || "").split(",").map(parseFloat);
        const nvUtil = nvv[0], nvTemp = nvv[1];
        const gpus = [];
        if (root._paths.igpu)
            gpus.push({
                name: root._shortName(root._paths.igpu_name, "iGPU"),
                util: busy >= 0 ? busy / 100 : -1,
                temp: igt >= 0 ? igt / 1000 : -1,
                asleep: false
            });
        if (root._paths.nv)
            gpus.push({
                name: root._shortName(root._paths.nv_name, "dGPU"),
                util: nvUtil >= 0 ? nvUtil / 100 : -1,
                temp: nvTemp >= 0 ? nvTemp : -1,
                asleep: asleep
            });
        root._gpus = gpus;
    }

    Component.onCompleted: _probe()

    onActiveChanged: {
        if (active && !_hwFound)
            _probe();
    }

    Process {
        id: _probeProc
        command: ["sh", "-c", `for h in /sys/class/hwmon/hwmon*; do
  case "$(cat "$h/name" 2>/dev/null)" in k10temp|coretemp) echo "cpu_hwmon $h" ;; esac
done
for d in /sys/class/drm/card*/device; do
  [ -f "$d/vendor" ] || continue
  v=$(cat "$d/vendor"); id=$(cat "$d/device")
  name=$(awk -v v="$v" -v d="$id" 'BEGIN { sub(/^0x/, "", v); sub(/^0x/, "", d) }
    /^[0-9a-f]/ { inv = $1 == v; next }
    inv && index($0, "\t" d "  ") == 1 { print substr($0, length(d) + 4); exit }' /usr/share/hwdata/pci.ids /usr/share/misc/pci.ids 2>/dev/null)
  case "$v" in
    0x10de) echo "nv $d"; echo "nv_name $name" ;;
    0x1002)
      echo "igpu $d"; echo "igpu_name $name"
      for h in "$d"/hwmon/hwmon*; do
        [ "$(cat "$h/name" 2>/dev/null)" = amdgpu ] && echo "igpu_hwmon $h"
      done ;;
  esac
done`]
        stdout: StdioCollector {
            id: _probeOut
            onStreamFinished: root._applyProbe(_probeOut.text)
        }
    }

    Process {
        id: _sampler
        stdout: StdioCollector {
            id: _sampleOut
            onStreamFinished: root._applySample(_sampleOut.text)
        }
    }

    Timer {
        interval: 1500
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: root._sample()
    }
}
