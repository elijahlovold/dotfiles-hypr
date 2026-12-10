import QtQuick
import qs.modules.theme

// Memory readout; sampled in SysStats (shared by both bars).
Text {
    id: root

    property bool full: true
    readonly property real usedKb: SysStats.memUsedKb
    readonly property real totalKb: SysStats.memTotalKb
    readonly property string icon: String.fromCharCode(0xf1c0) // fa-database

    function fmt(kb) {
        return (kb / (1024 * 1024)).toFixed(1);
    }

    text: root.full
        ? root.icon + "  " + root.fmt(root.usedKb).padStart(root.fmt(root.totalKb).length, " ") + " / " + root.fmt(root.totalKb) + "G"
        : root.icon + "  " + Math.round(100 * root.usedKb / root.totalKb).toString().padStart(3, " ") + "%"
    color: Theme.text
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
}
