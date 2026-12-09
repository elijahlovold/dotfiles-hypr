pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.bambu

// Mirrors the old i3status-rust config.toml (full) / config_short.toml
// (short) split, now grouped into pills by rough category instead of one
// flat row: Media / Tasks / System / Connectivity / Status / Time / Date /
// Tray.
// Per-widget full/short gating is preserved exactly as it was before the
// regroup (see comments) even though several are currently disabled.
//
// Every gated Loader also sets `visible: active`: a Loader keeps its last
// item's size after deactivating, so when `full` flips true->false (a
// screen that is briefly landscape on hotplug, then portrait) the dead
// Loaders would otherwise leave empty gaps in the Row.
Row {
    id: root

    required property bool full
    required property bool showTray

    spacing: 8

    // Media - pill collapses fully when both are silent. Ambiance stays
    // visible whenever Music is (so its icon rides along next to the
    // track), and independently whenever ambiance itself is playing (so
    // it's always clickable to stop); Separator only shows alongside Music
    // since Ambiance's own visibility is a superset of Music's.
    Pill {
        Music { id: musicWidget }

        Loader {
            active: root.full
            visible: active
            sourceComponent: Pill {
                Separator { visible: musicWidget.visible }
                Ambiance {
                    id: ambianceWidget
                    visible: ambianceWidget.playing || musicWidget.visible
                }
            }
        }
    }

    // Tasks / background sync - full-bar only (Pomodoro was previously
    // ungated/shown on both bars; if re-enabled, give it its own pill
    // instead of putting it here, or it'll disappear from the short bar).
    Loader {
        active: root.full
        visible: active
        sourceComponent: Pill {
            Homelab {}
        }
    }

    // Status - Bambu collapses to nothing whenever the printer isn't
    // actively printing/paused (same convention as Music with nothing
    // playing), so this pill only ever appears while a print is running.
    Pill {
        Bambu {}
    }

    // AI coding agents - collapses to nothing with none running. The
    // condition lives on the Pill, not the widget: a Pill hides itself
    // when its Row is empty, and a Row skips children that are hidden
    // through an ancestor, so a widget that starts hidden can never bring
    // its own Pill back.
    Pill {
        visible: AgentsState.agents.length > 0
        Agents {}
    }

    Pill {
        Stator {}
    }

    // Removable drives / MTP phones - same collapse-when-empty convention.
    Pill {
        Drives {}
    }

    // System - GPU | CPU | Mem, grouped in SysMon so hovering any of them
    // opens the resource monitor popup. Re-enabling Hueshift/DiskIo below
    // needs a Separator {} added next to them too.
    Pill {
        // Loader { active: root.full; sourceComponent: Hueshift {} }
        SysMon {
            full: root.full
        }
        // Loader { active: root.full; sourceComponent: DiskIo {} }
    }

    // Dev boards - collapses to nothing whenever no ttyUSB*/ttyACM* device
    // is attached, same convention as the Bambu pill above.
    Pill {
        SerialWatcher {}
    }

    // Connectivity - the camera (and its separator) only with one plugged in.
    Pill {
        Network {}
        Separator {}
        Loader {
            active: root.full
            visible: active
            sourceComponent: Row {
                spacing: 10
                Bluetooth {}
                Separator {}
            }
        }
        Camera {
            visible: CameraState.devices.length > 0
        }
        Separator {
            visible: CameraState.devices.length > 0
        }
        Sound {}
    }

    // Structural theme
    Loader {
        active: root.full
        visible: active
        sourceComponent: Pill {
            ThemeSwitcherWidget {}
            Separator {}
            DrawToggle {}
            Separator {}
            ScreenRec {}
            Separator {}
            DesktopWidgetToggle {}
        }
    }

    // Time - countdown timers ride along with the clock
    Pill {
        Timers {}
        Separator {}
        Clock {}
        Separator {}
        Today {
            full: root.full
        }
    }

    // Tray
    Loader {
        active: root.showTray
        visible: active
        sourceComponent: Pill {
            Tray {}
            Separator {}
            NotificationBell {}
        }
    }
}
