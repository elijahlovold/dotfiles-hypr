import QtQuick
import qs.modules.theme

// The hit area of a bar pill that owns a PopupOpener: reaches up through
// the gap above the pill to the screen edge (overshoot past the bar's top
// is simply off-surface) and forwards hover to the opener.
//
// Default clicks: right toggles the docked popup, left the floating one.
// Turn either off (rightDocks/leftFloats) and handle that button in the
// instance's own onClicked - both handlers run, the instance's second.
//
//   PillMouseArea {
//       opener: opener
//   }
MouseArea {
    id: area

    property PopupOpener opener: null
    property bool rightDocks: true
    property bool leftFloats: true

    anchors.fill: parent
    anchors.topMargin: -Theme.barHeight
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: opener !== null
    cursorShape: Qt.PointingHandCursor

    onEntered: opener?.hoverEntered()
    onExited: opener?.hoverExited()
    onPositionChanged: mouse => opener?.hoverMoved(mapToItem(null, mouse.x, mouse.y))
    onClicked: mouse => {
        if (!opener)
            return;
        if (mouse.button === Qt.RightButton && rightDocks)
            opener.toggle();
        else if (mouse.button === Qt.LeftButton && leftFloats)
            opener.toggleFloating();
    }
}
