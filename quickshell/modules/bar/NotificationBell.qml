pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme
import qs.modules.common
import qs.modules.notifications

// Hover opens the inbox preview (missed/timed-out notifications, see
// NotificationsStore), left-click opens it floating; right-click clears it
// outright. Same opener-widget shape as Music.qml/Clock.qml.
Item {
    id: root

    readonly property string icon: String.fromCharCode(0xf0f3) // fa-bell
    property bool previewOpen: false

    implicitWidth: contentRow.width
    implicitHeight: contentRow.height
    width: implicitWidth
    height: implicitHeight

    Row {
        id: contentRow
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: NotificationsStore.inbox.length > 0
            text: NotificationsStore.inbox.length
            color: Theme.accent
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 3
            font.bold: true
        }
    }

    PillMouseArea {
        opener: opener
        rightDocks: false
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                NotificationsStore.clearInbox();
        }
    }

    PopupOpener {
        id: opener
        widget: root
        name: "notifications"
        popup: NotificationInboxPreview {
            anchorItem: root
        }
    }
}
