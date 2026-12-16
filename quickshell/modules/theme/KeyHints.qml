import QtQuick

// One wrapped line of key hints, shown only while KeyHelp.shown (toggled
// with the help key, ShellKeys.help):
//   j/k move   ⏎ open   u unmount   ? hide keys
//
// `hints` entries are { key, label } plus an optional `run` callback, which
// makes that hint clickable (so a hint doubles as a button for mouse users).
// Hidden, it takes no space in a Column/Row/Flow.
Flow {
    id: root

    property var hints: []
    property int pixelSize: Theme.fontSize - 3
    // Adds "<help key> hide keys" at the end - turn off where the help key
    // does something else at the moment (typing into a search, a panel's own
    // binding for the same key).
    property bool showToggle: true

    readonly property var allHints: root.showToggle ? root.hints.concat([{ key: KeyHelp.key, label: "hide keys", run: KeyHelp.toggle }]) : root.hints

    visible: KeyHelp.shown && root.allHints.length > 0
    // Flow's spacing is both ways - rows stay tight, the gap between hints
    // is each hint's right padding.
    spacing: 2

    Repeater {
        model: root.allHints
        delegate: Text {
            id: hint
            required property var modelData
            readonly property bool clickable: typeof hint.modelData.run === "function"

            textFormat: Text.StyledText
            text: "<font color=\"" + Theme.accent + "\">" + hint.modelData.key + "</font> " + hint.modelData.label
            color: hintMa.containsMouse ? Theme.text : Theme.dimText
            font.family: Theme.fontFamily
            font.pixelSize: root.pixelSize
            rightPadding: Math.round(root.pixelSize * 1.2)

            MouseArea {
                id: hintMa
                anchors.fill: parent
                enabled: hint.clickable
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: hint.modelData.run()
            }
        }
    }
}
