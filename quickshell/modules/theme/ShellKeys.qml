pragma Singleton
import QtQuick
import Quickshell

// Shell-wide key settings - keys every popup and panel shares, as opposed
// to a module's own bindings (KeytreeConfig, ClipboardConfig, ...).
Singleton {
    // Toggles key hints everywhere (KeyHelp). A single character, matched on
    // the typed text, so shifted symbols work as typed ("?", "!", ...).
    // A panel's own binding for the same key wins there (keytree's
    // searchBins is "?" too); hints are global, so toggling them anywhere
    // else still shows them in that panel. Panels with a search field only
    // take it while the field is empty.
    readonly property string help: "?"
}
