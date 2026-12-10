pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme
import qs.modules.common

// Webcam widget, next to Sound in the connectivity pill (state in
// CameraState.qml, event-driven). Hover or right-click opens CameraPreview
// docked (small live view + controls), left-click opens it floating (large
// view, controls beside it). The glyph turns accent while a live view has
// the camera. RightCluster hides it with no camera plugged in.
Item {
    id: root

    readonly property string icon: String.fromCharCode(0xf030) // fa-camera
    property bool previewOpen: false

    implicitWidth: label.width
    implicitHeight: label.height
    width: implicitWidth
    height: implicitHeight

    Text {
        id: label
        text: root.icon
        color: CameraState.streaming > 0 ? Theme.accent : Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    PillMouseArea {
        opener: opener
    }

    PopupOpener {
        id: opener
        widget: root
        name: "camera"
        popup: CameraPreview {
            anchorItem: root
        }
    }
}
