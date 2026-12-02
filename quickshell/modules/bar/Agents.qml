pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme
import qs.modules.common

// AI coding agents (state in AgentsState.qml): robot glyph + active/total,
// active being every agent not sitting idle. Turns accent and pulses while
// any agent is waiting on you. Its Pill (RightCluster) collapses with no
// agents running. Hover or right-click opens AgentsPreview docked,
// left-click floating; Super+P a from the keytree.
Item {
    id: root

    readonly property string iconRobot: String.fromCodePoint(0xf06a9) // md-robot
    readonly property bool needsInput: AgentsState.needsInputCount > 0
    property bool previewOpen: false

    implicitWidth: label.width
    implicitHeight: label.height
    width: implicitWidth
    height: implicitHeight

    Text {
        id: label
        text: root.iconRobot + "  " + (AgentsState.workingCount + AgentsState.needsInputCount) + "/" + AgentsState.agents.length
        color: root.needsInput ? Theme.accent : Theme.text
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold: root.needsInput

        SequentialAnimation on opacity {
            running: root.needsInput
            loops: Animation.Infinite
            onRunningChanged: if (!running)
                label.opacity = 1
            NumberAnimation {
                to: 0.35
                duration: 900
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                to: 1
                duration: 900
                easing.type: Easing.InOutSine
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        // Reaches up through the gap above the pill to the screen edge
        // (overshoot past the bar's top is simply off-surface).
        anchors.topMargin: -Theme.barHeight
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: opener.hoverEntered()
        onExited: opener.hoverExited()
        onPositionChanged: mouse => opener.hoverMoved(mapToItem(null, mouse.x, mouse.y))
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                opener.toggle();
            else
                opener.toggleFloating();
        }
    }

    PopupOpener {
        id: opener
        widget: root
        name: "agents"
        popup: AgentsPreview {
            anchorItem: root
        }
    }
}
