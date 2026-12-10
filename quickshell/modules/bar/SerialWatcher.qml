pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme
import qs.modules.common

// Connected USB-serial boards (SerialState). Same collapse-when-empty
// convention as Music.qml - invisible whenever nothing is attached, a
// pill/count whenever something is.
Item {
    id: root

    readonly property string icon: String.fromCharCode(0xf1e6) // fa-plug
    readonly property var devices: SerialState.devices
    property bool previewOpen: false

    visible: root.devices.length > 0
    implicitWidth: label.width
    implicitHeight: label.height
    width: implicitWidth
    height: implicitHeight

    Text {
        id: label
        text: root.icon + "  " + root.devices.length
        color: Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    PillMouseArea {
        opener: opener
    }

    PopupOpener {
        id: opener
        widget: root
        name: "serial"
        popup: SerialPreview {
            anchorItem: root
            devices: root.devices
        }
    }
}
