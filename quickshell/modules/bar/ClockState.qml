pragma Singleton
import QtQuick
import Quickshell

// Which ClockFace design ClockPreview shows, shared by every bar. Starts on
// ClockConfig.defaultDesign and keeps whatever n/p picked across popup
// opens for the rest of the session (not saved: a reload goes back to the
// configured default).
Singleton {
    id: root

    readonly property var names: ["Wall", "Flip", "Seven-segment", "Tape", "HUD", "Binary", "Orbital"]
    property int design: Math.max(0, root.names.indexOf(ClockConfig.defaultDesign))
}
