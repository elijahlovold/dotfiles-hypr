import QtQuick
import qs.modules.theme

// Outlined label button, optionally with a leading glyph (`icon`). `active`
// keeps it highlighted (a toggle that's on); `danger` turns the glyph and
// outline red on hover.
//
//   TextButton {
//       icon: String.fromCodePoint(0xf01ea) // md-eject
//       text: "Eject"
//       danger: true
//       onTriggered: root.eject()
//   }
Rectangle {
    id: textButton

    signal triggered
    property string text: ""
    property string icon: ""
    property bool active: false
    property bool danger: false
    readonly property bool hovered: buttonMa.containsMouse

    implicitWidth: buttonRow.implicitWidth + 16
    implicitHeight: buttonLabel.implicitHeight + 6
    radius: 4
    color: buttonMa.containsMouse || textButton.active ? Theme.hoverBg : "transparent"
    border.width: 1
    border.color: textButton.active ? Theme.accent : buttonMa.containsMouse && textButton.danger ? Theme.error : Theme.pillBorder

    Row {
        id: buttonRow
        anchors.centerIn: parent
        spacing: 6
        Text {
            visible: textButton.icon.length > 0
            text: textButton.icon
            color: buttonMa.containsMouse ? (textButton.danger ? Theme.error : Theme.accent) : Theme.dimText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 3
        }
        Text {
            id: buttonLabel
            text: textButton.text
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 4
        }
    }

    MouseArea {
        id: buttonMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: textButton.triggered()
    }
}
