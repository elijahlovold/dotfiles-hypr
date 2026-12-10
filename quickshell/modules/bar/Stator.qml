pragma ComponentBehavior: Bound
import QtQuick

PollingLabel {
    id: statorLabel

    output: StatorState.output
    prefix: "󱇯  "
    popupName: "stator"
    leftClickCommand: ["qs", "ipc", "call", "keytree", "toggle", "stator"]
    onCommandRun: StatorState.refresh()
    popupComponent: Component {
        StatorPreview {
            anchorItem: statorLabel
        }
    }
}
