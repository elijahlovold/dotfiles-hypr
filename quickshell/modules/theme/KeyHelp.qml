pragma Singleton
import QtQuick
import Quickshell

// Shell-wide "show key hints" switch. Every popup and panel draws its key
// hints (a KeyHints line: "j/k move  ⏎ open  …") only while this is on, so
// normal use stays clean and a new user can press the help key
// (ShellKeys.help, "?" by default) anywhere to learn what the keys do - and
// again to hide them. One switch for the whole shell:
// turning it on in one popup shows hints in all of them until it's turned
// off. Survives config reloads, not a restart.
//
// Wiring a surface:
//   - PillPopups: set `keyHints` on the popup; the help key and the hint
//     line come free (VimKeys reports the help key as "help").
//   - Other panels: `if (KeyHelp.matches(event)) KeyHelp.toggle()` in their
//     key handler (after their own bindings, and only outside text entry),
//     and a KeyHints { hints: [...] } where the line should go.
Singleton {
    id: root

    readonly property bool shown: persist.shown

    readonly property string key: ShellKeys.help

    function matches(event) {
        return root.key.length > 0 && event.text === root.key
               && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
    }

    function toggle() {
        persist.shown = !persist.shown;
    }

    PersistentProperties {
        id: persist
        reloadableId: "keyHelp"

        property bool shown: false
    }
}
