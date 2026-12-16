import QtQuick

// KeyHints on their own small card, for full-screen panels (keytree,
// clipboard, image picker, ...) that float the strip just under their panel
// instead of reflowing it:
//
//   KeyHintsPill {
//       anchors.top: contentItem.bottom
//       anchors.topMargin: 10
//       anchors.horizontalCenter: contentItem.horizontalCenter
//       maxWidth: contentItem.width
//       hints: [{ key: "⏎", label: "copy" }, { key: "esc", label: "close" }]
//   }
//
// Only there while KeyHelp.shown, like every hint line.
Rectangle {
    id: root

    property alias hints: line.hints
    // Off where the help key does something else right now.
    property alias showToggle: line.showToggle
    property real maxWidth: 600

    // Not line.visible: a child reads false while its parent is hidden.
    visible: KeyHelp.shown && line.allHints.length > 0
    width: Math.ceil(line.childrenRect.width) + 24
    height: Math.ceil(line.childrenRect.height) + 14
    radius: 8
    color: Theme.pillBg
    border.width: 1
    border.color: Theme.pillBorder

    KeyHints {
        id: line
        x: 12
        y: 7
        width: root.maxWidth - 24
    }
}
