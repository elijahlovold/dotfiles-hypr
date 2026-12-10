pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.theme
import qs.modules.common

// Generic "show a polled script's stdout" widget - the QML equivalent of an
// i3status-rust `custom` block / waybar `custom/*` module. The polling
// itself lives in a singleton (e.g. StatorState) so every bar shares one
// process; `commandRun` fires after a click command so it can re-poll.
Text {
    id: root

    property string output: ""
    property string prefix: ""
    property list<string> leftClickCommand: []
    property list<string> rightClickCommand: []
    // Optional right-click popup (e.g. StatorPreview.qml) - takes priority
    // over rightClickCommand when set. Instantiated component must expose
    // `required property Item anchorItem` and `readonly property bool hovered`
    // (see MusicPreview.qml/CalendarPreview.qml for the established shape).
    property Component popupComponent: null
    // Name for keyboard/IPC opening (qs ipc call barpopup open <name>);
    // empty = not registered.
    property string popupName: ""

    property bool previewOpen: false

    signal commandRun

    text: root.output.length > 0 ? root.prefix + root.output : ""
    visible: root.text.length > 0
    color: Theme.text
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize

    PillMouseArea {
        opener: opener
        rightDocks: root.popupComponent !== null
        leftFloats: false
        enabled: root.leftClickCommand.length > 0 || root.rightClickCommand.length > 0 || root.popupComponent !== null
        hoverEnabled: root.popupComponent !== null
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton && rightDocks)
                return;
            const cmd = mouse.button === Qt.LeftButton ? root.leftClickCommand : root.rightClickCommand;
            if (cmd.length > 0) {
                Quickshell.execDetached(cmd);
                root.commandRun();
            }
        }
    }

    PopupOpener {
        id: opener
        widget: root
        name: root.popupComponent !== null ? root.popupName : ""
        available: root.popupComponent !== null
        popup: root.popupComponent
    }
}
