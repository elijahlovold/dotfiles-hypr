pragma Singleton
import QtQuick
import Quickshell

// Which ClockFace design ClockPreview shows, shared by every bar. Starts on
// ClockConfig.defaultDesign and keeps whatever n/p picked across popup
// opens for the rest of the session (not saved: a reload goes back to the
// configured default).
Singleton {
    id: root

    // Design name, as in ClockFace.designs.
    property string design: ClockConfig.defaultDesign
}
