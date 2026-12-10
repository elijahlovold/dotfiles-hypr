import QtQuick
import qs.modules.theme
import qs.modules.common

// The System pill's content (GPU | CPU | Mem) as one hover target for
// SysMonPreview. The three readouts share SysStats' light polling; all the
// detailed sampling lives inside the popup and only runs while it's open.
Item {
    id: root

    property bool full: true
    property bool previewOpen: false

    implicitWidth: row.width
    implicitHeight: row.height
    width: implicitWidth
    height: implicitHeight

    Row {
        id: row
        spacing: 10

        AmdGpu {
            full: root.full
        }
        Separator {}
        Cpu {
            full: root.full
        }
        Separator {}
        Memory {
            full: root.full
        }
    }

    PillMouseArea {
        opener: opener
    }

    PopupOpener {
        id: opener
        widget: root
        name: "sysmon"
        popup: SysMonPreview {
            anchorItem: root
        }
    }
}
