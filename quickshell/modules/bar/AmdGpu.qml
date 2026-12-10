import QtQuick
import qs.modules.theme

// GPU readout from amdgpu's sysfs ABI; sampled in SysStats (shared by both
// bars) instead of shelling out to ~/waybar/scripts/amdgpu.sh.
Text {
    id: root

    readonly property string icon: ""

    property bool full: true
    readonly property int busyPercent: SysStats.gpuBusyPercent
    readonly property real vramUsedGb: SysStats.gpuVramUsedGb
    readonly property real vramTotalGb: SysStats.gpuVramTotalGb

    text: full
        ? root.icon + "  " + root.busyPercent.toString().padStart(3, " ") + "%  " + root.vramUsedGb.toFixed(1).padStart(root.vramTotalGb.toFixed(1).length, " ") + " / " + root.vramTotalGb.toFixed(1) + "G"
        : root.icon + "  " + root.busyPercent.toString().padStart(3, " ") + "%"

    color: Theme.text
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
}
