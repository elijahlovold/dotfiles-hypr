pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.theme
import qs.modules.common

// Today's date, in its own pill next to the clock. Hover or right-click
// opens CalendarPreview, left-click opens it floating (year view + agenda),
// middle-click opens today's daily note in nvim - the same command
// CalendarPreview's openDailyNote() runs for a clicked day.
Item {
    id: root

    property bool full: true
    property bool previewOpen: false

    readonly property string calendarIcon: String.fromCharCode(0xf073) // fa-calendar

    implicitWidth: dateText.width
    implicitHeight: dateText.height
    width: implicitWidth
    height: implicitHeight

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Text {
        id: dateText
        text: root.calendarIcon + "  " + Qt.formatDateTime(clock.date, root.full ? "ddd, MM/dd/yy" : "MM/dd/yy")
        color: Theme.dimText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    PillMouseArea {
        opener: opener
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton) {
                const date = Qt.formatDateTime(clock.date, "yyyy-MM-dd");
                Quickshell.execDetached(["alacritty", "-e", "sh", "-c", 'nvim "$(todays-notes "$1")"', "sh", date]);
            }
        }
    }

    PopupOpener {
        id: opener
        widget: root
        name: "calendar"
        popup: CalendarPreview {
            anchorItem: root
        }
    }
}
