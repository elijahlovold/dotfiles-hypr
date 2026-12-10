import QtQuick
import qs.modules.theme

// The popups' one-line text box: a rounded hover-bg box holding a TextInput,
// with an optional dim placeholder, an optional dim prefix label inside the
// box ("hex"), and a red border while `error` is true. Callers reach the
// TextInput through `input` (text, focus, onTextEdited) and handle its keys
// with onKeyPressed (set event.accepted to keep a key; unaccepted keys go
// on to the TextInput and then up to the popup as usual).
//
//   InputBox {
//       id: box
//       width: 120
//       placeholder: "7:4"
//       validator: RegularExpressionValidator { regularExpression: /^\d*$/ }
//       input.onTextEdited: root.apply(box.input.text)
//       onKeyPressed: event => root.navKey(event)
//   }
Rectangle {
    id: box

    property alias input: input
    property string placeholder
    property string prefix
    property alias validator: input.validator
    property bool error: false
    // Clip long text to the box (off lets it run past the right edge).
    property alias clipText: input.clip

    signal keyPressed(var event)

    height: 26
    radius: 4
    color: Theme.hoverBg
    border.color: box.error ? Theme.error : Theme.pillBorder
    border.width: 1

    Text {
        id: prefixText
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        visible: box.prefix.length > 0
        text: box.prefix
        color: Theme.dimText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 4
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.margins: 6
        anchors.leftMargin: box.prefix.length > 0 ? 6 + prefixText.width + 4 : 6
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 3
        selectByMouse: true
        Keys.onPressed: event => box.keyPressed(event)

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: box.placeholder.length > 0 && input.text.length === 0
            text: box.placeholder
            color: Theme.dimText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 3
        }
    }
}
