pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The bar's light CPU / memory / GPU readouts (Cpu.qml, Memory.qml,
// AmdGpu.qml), sampled once here and shared by every bar instead of each
// bar polling /proc and sysfs on its own. Straight FileView reads, no
// subprocess. The detailed sampling for SysMonPreview stays in the popup
// and only runs while it's open.
Singleton {
    id: root

    // ---- CPU (/proc/stat, every 2s) ----

    property real cpuUsage: 0
    property list<real> coreUsages: []
    property var previousStats: null
    property var previousCoreStats: []

    function parseCoreLines(text) {
        const cores = [];
        for (const line of text.split("\n")) {
            const m = line.match(/^cpu(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)/);
            if (!m)
                continue;
            const stats = m.slice(2).map(Number);
            const total = stats.reduce((a, b) => a + b, 0);
            const idle = stats[3];
            cores.push({
                total,
                idle
            });
        }
        return cores;
    }

    FileView {
        id: statFile
        path: "/proc/stat"
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            statFile.reload();
            const text = statFile.text();

            const aggMatch = text.match(/^cpu\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)/);
            if (aggMatch) {
                const stats = aggMatch.slice(1).map(Number);
                const total = stats.reduce((a, b) => a + b, 0);
                const idle = stats[3];
                if (root.previousStats) {
                    const totalDiff = total - root.previousStats.total;
                    const idleDiff = idle - root.previousStats.idle;
                    root.cpuUsage = totalDiff > 0 ? 1 - idleDiff / totalDiff : 0;
                }
                root.previousStats = {
                    total,
                    idle
                };
            }

            const cores = root.parseCoreLines(text);
            const usages = [];
            for (let i = 0; i < cores.length; i++) {
                const prev = root.previousCoreStats[i];
                if (prev) {
                    const totalDiff = cores[i].total - prev.total;
                    const idleDiff = cores[i].idle - prev.idle;
                    usages.push(totalDiff > 0 ? 1 - idleDiff / totalDiff : 0);
                } else {
                    usages.push(0);
                }
            }
            root.previousCoreStats = cores;
            root.coreUsages = usages;
        }
    }

    // ---- Memory (/proc/meminfo, every 3s) ----

    property real memUsedKb: 0
    property real memTotalKb: 1

    FileView {
        id: meminfoFile
        path: "/proc/meminfo"
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            meminfoFile.reload();
            const text = meminfoFile.text();
            const total = Number(text.match(/MemTotal:\s+(\d+)/)?.[1] ?? 1);
            const available = Number(text.match(/MemAvailable:\s+(\d+)/)?.[1] ?? 0);
            root.memTotalKb = total;
            root.memUsedKb = total - available;
        }
    }

    // ---- GPU (amdgpu sysfs ABI, every 3s) ----

    // Fixed to card1. SysMonPreview.discover() instead picks the amdgpu
    // hwmon with the most VRAM; whether that's always card1 depends on the
    // machine (simpledrm / an iGPU can take card0 or card1), so it isn't
    // shared here.
    readonly property string gpuDevicePath: "/sys/class/drm/card1/device"
    property int gpuBusyPercent: 0
    property real gpuVramUsedGb: 0
    property real gpuVramTotalGb: 1

    FileView {
        id: busyFile
        path: root.gpuDevicePath + "/gpu_busy_percent"
    }
    FileView {
        id: vramUsedFile
        path: root.gpuDevicePath + "/mem_info_vram_used"
    }
    FileView {
        id: vramTotalFile
        path: root.gpuDevicePath + "/mem_info_vram_total"
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            // reload() is async - reading .text() back in the same tick
            // right after calling it returns last cycle's content, not this
            // one. Harmless for values that are already re-polled every
            // tick (they're perpetually "one interval behind", invisible at
            // this refresh rate) but fatal for a value only ever read once,
            // which is why vramTotal moved from a one-shot Component
            // .onCompleted read (where "one behind" meant "never correct")
            // into this recurring timer alongside the other two.
            busyFile.reload();
            vramUsedFile.reload();
            vramTotalFile.reload();
            root.gpuBusyPercent = parseInt(busyFile.text().trim()) || 0;
            root.gpuVramUsedGb = Number(vramUsedFile.text().trim()) / (1024 * 1024 * 1024);
            root.gpuVramTotalGb = Number(vramTotalFile.text().trim()) / (1024 * 1024 * 1024) || 1;
        }
    }
}
