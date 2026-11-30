pragma Singleton
import QtQuick
import Quickshell

// Clock popup (ClockPreview) settings.
Singleton {
    // Design the popup starts on after a shell (re)load, by name:
    // "Wall", "Flip", "Seven-segment", "Tape", "HUD", "Binary", "Orbital"
    // (see ClockFace.designs). n/p in the popup cycles from there; the pick
    // then sticks until the next reload.
    readonly property string defaultDesign: "Wall"
}
