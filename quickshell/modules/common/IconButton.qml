import QtQuick
import qs.modules.theme

// Small clickable glyph (popup row / tile actions). Dim until hovered (or
// `active`), then accent - red instead for a `danger` action.
//
//   IconButton {
//       text: String.fromCharCode(0xf021) // fa-refresh
//       onTriggered: root.refresh()
//   }
Text {
    id: iconButton

    signal triggered
    property bool active: false
    property bool danger: false
    readonly property bool hovered: iconMa.containsMouse

    color: iconMa.containsMouse ? (iconButton.danger ? Theme.error : Theme.accent) : iconButton.active ? Theme.accent : Theme.dimText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize - 1
    anchors.verticalCenter: parent?.verticalCenter

    MouseArea {
        id: iconMa
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: iconButton.triggered()
    }
}
