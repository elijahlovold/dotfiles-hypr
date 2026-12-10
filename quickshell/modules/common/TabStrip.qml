pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme

// A row of clickable tab names, the current one bold in the accent colour.
// Clicking only emits tabClicked(index); the caller decides what switching
// means (and sets `current`).
//
//   TabStrip {
//       spacing: 12
//       tabs: ["Divider", "LED"]
//       current: popup.tab
//       onTabClicked: index => popup.switchTab(index)
//   }
Row {
    id: strip

    property var tabs: []
    property int current: 0

    signal tabClicked(int index)

    Repeater {
        model: strip.tabs
        delegate: Text {
            required property string modelData
            required property int index
            text: modelData
            color: strip.current === index ? Theme.accent : Theme.dimText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 3
            font.bold: strip.current === index

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: strip.tabClicked(index)
            }
        }
    }
}
