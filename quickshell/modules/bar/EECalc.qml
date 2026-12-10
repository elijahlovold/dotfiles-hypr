pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme
import qs.modules.common

// EE calculators (divider, LED resistor, E-series, colour code) - see
// EECalcPreview. Hover or right-click opens the popup (left-click:
// floating). Lives in OffBarWidgets by default, so it's reached from the
// keytree (Super+U) rather than taking bar space.
Item {
    id: root

    readonly property string icon: String.fromCharCode(0xf0e7) // fa-bolt
    property bool previewOpen: false

    implicitWidth: label.width
    implicitHeight: label.height
    width: implicitWidth
    height: implicitHeight

    Text {
        id: label
        text: root.icon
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
        name: "eecalc"
        popup: EECalcPreview {
            anchorItem: root
        }
    }
}
