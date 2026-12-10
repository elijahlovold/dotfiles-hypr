import QtQuick
import qs.modules.theme
import qs.modules.bolt

// CPU readout; sampled in SysStats (shared by both bars).
Text {
    id: root

    readonly property string blocks: "▁▂▃▄▅▆▇█"
    readonly property string icon: String.fromCharCode(0xf2db) // fa-microchip

    property bool full: true
    readonly property real usage: SysStats.cpuUsage
    readonly property list<real> coreUsages: SysStats.coreUsages

    text: full
        ? root.icon + "  " + root.sparkline(root.coreUsages) + " " + (root.usage * 100).toFixed(1).padStart(5, " ") + "%"
        : root.icon + "  " + Math.round(root.usage * 100).toString().padStart(3, " ") + "%"

    color: Theme.text
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize

    function sparkline(usages) {
        let s = "";
        for (const u of usages)
            s += root.blocks[Math.min(7, Math.max(0, Math.floor(u * 8)))];
        return s;
    }

    // Source of the bolt when btop opens (BoltConfig.open.apps).
    BoltAnchor {
        name: "cpu"
    }
}
