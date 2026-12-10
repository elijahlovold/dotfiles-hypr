pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.modules.theme

// Single panel window (pinned to the primary output, same as
// DesktopOverlayWindow) stacking every currently-tracked popup top to
// bottom in the top-right corner. Content-driven size: height tracks
// list.contentHeight so the window never reserves more space than the
// current popups need.
PanelWindow {
    id: root

    required property var popups

    signal dismissAll

    screen: MonitorRoles.primaryScreen()

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:notifications"
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    color: "transparent"

    anchors {
        top: true
        right: true
    }
    margins {
        top: Theme.barHeight + 8
        right: 8
    }

    implicitWidth: 340
    implicitHeight: Math.min(list.contentHeight, screen.height * 0.8)

    // Scrolls (wheel) once the stack outgrows the window, so no card is
    // ever out of reach. With two or more cards a "clear all" row heads it.
    ListView {
        id: list
        anchors.fill: parent
        spacing: 8
        model: root.popups
        interactive: list.contentHeight > list.height
        boundsBehavior: Flickable.StopAtBounds

        header: Item {
            width: list.width
            height: root.popups.length > 1 ? clearAll.height + list.spacing : 0
            visible: root.popups.length > 1

            Rectangle {
                id: clearAll
                anchors.right: parent.right
                implicitWidth: clearLabel.width + 16
                implicitHeight: clearLabel.height + 8
                radius: 6
                color: clearArea.containsMouse ? Theme.hoverBg : Theme.pillBg
                border.color: Theme.pillBorder
                border.width: 1

                Text {
                    id: clearLabel
                    anchors.centerIn: parent
                    text: "Clear all (" + root.popups.length + ")"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                }

                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.dismissAll()
                }
            }
        }

        add: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150 }
        }
        remove: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: 150 }
        }
        displaced: Transition {
            NumberAnimation { property: "y"; duration: 150 }
        }

        delegate: NotificationCard {
            id: delegateRoot
            required property var modelData
            width: list.width
            notification: delegateRoot.modelData
        }
    }
}
