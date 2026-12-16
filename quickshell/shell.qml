import QtQml
import Quickshell
import qs.modules.bar
import qs.modules.keytree
import qs.modules.imagepicker
import qs.modules.keybinds
import qs.modules.desktop
import qs.modules.theme
import qs.modules.reticle
import qs.modules.draw
import qs.modules.notifications
import qs.modules.clipboard
import qs.modules.overlay
import qs.modules.gif
import qs.modules.screens
import qs.modules.dictate

ShellRoot {
    // Singletons are created on first use; touch the ones that own an
    // IpcHandler so `qs ipc call` works before anything else references them.
    Component.onCompleted: [Gif, ImagePicker, Keybinds, Screens, Dictate]
    Connections {
        target: Quickshell

        function onReloadCompleted() {
            Quickshell.inhibitReloadPopup();
            Quickshell.execDetached(["notify-send", "-t", "1000", "-u", "low", "-a", "Quickshell", "Quickshell", "Reloaded"]);
        }

        function onReloadFailed(errorString) {
            Quickshell.inhibitReloadPopup();
            // Category tags it for NotificationCard's click-to-copy.
            Quickshell.execDetached(["notify-send", "-u", "critical", "-c", "quickshell.error", "-a", "Quickshell", "Quickshell", "Reload failed: " + errorString]);
        }
    }

    OverlayHost {}
    Bar {}
    Keytree {}
    Desktop {}
    ThemeSwitcher {}
    Reticle {}
    Draw {}
    Notifications {}
    Clipboard {}
}
