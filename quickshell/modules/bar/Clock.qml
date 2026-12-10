pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.theme
import qs.modules.common

// Time of day. Hover or right-click opens ClockPreview (millisecond clock on
// the picked ClockFace design), left-click opens it floating as the design
// gallery. The date lives in its own pill (Today.qml).
Item {
    id: root

    property bool previewOpen: false

    readonly property string clockIcon: String.fromCharCode(0xf017) // fa-clock-o

    implicitWidth: timeText.width
    implicitHeight: timeText.height
    width: implicitWidth
    height: implicitHeight

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Text {
        id: timeText
        text: root.clockIcon + "  " + Qt.formatDateTime(clock.date, "hh:mm")
        color: Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold: true
    }

    PillMouseArea {
        opener: opener
    }

    PopupOpener {
        id: opener
        widget: root
        name: "clock"
        popup: ClockPreview {
            anchorItem: root
        }
    }
}
