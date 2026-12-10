pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme
import qs.modules.common

// Left-click toggles a region recording (slurp -> wl-screenrec, see
// scripts/hypr-screenrec), right-click opens ScreenRecPreview for the other
// modes and recent files. Shows a red dot + elapsed time while recording.
Item {
    id: root

    readonly property string iconIdle: String.fromCharCode(0xf03d) // fa-video-camera
    readonly property string iconRec: String.fromCharCode(0xf111) // fa-circle
    property bool previewOpen: false
    property real now: Date.now() / 1000

    readonly property string elapsed: {
        const s = Math.max(0, Math.floor(root.now - ScreenRecState.startedAt));
        return "%1:%2".arg(String(Math.floor(s / 60)).padStart(2, "0")).arg(String(s % 60).padStart(2, "0"));
    }

    implicitWidth: contentRow.width
    implicitHeight: contentRow.height
    width: implicitWidth
    height: implicitHeight

    Timer {
        interval: 1000
        running: ScreenRecState.recording
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now() / 1000
    }

    Row {
        id: contentRow
        spacing: 6

        Text {
            id: recIcon
            anchors.verticalCenter: parent.verticalCenter
            text: ScreenRecState.recording ? root.iconRec : root.iconIdle
            color: ScreenRecState.recording ? Theme.error : Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: ScreenRecState.recording ? Theme.fontSize - 4 : Theme.fontSize

            SequentialAnimation on opacity {
                running: ScreenRecState.recording
                loops: Animation.Infinite
                onRunningChanged: if (!running) recIcon.opacity = 1
                NumberAnimation { to: 0.3; duration: 700 }
                NumberAnimation { to: 1; duration: 700 }
            }
        }

        Text {
            visible: ScreenRecState.recording
            anchors.verticalCenter: parent.verticalCenter
            text: root.elapsed
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
        }
    }

    PillMouseArea {
        opener: opener
        leftFloats: false
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                return;
            root.previewOpen = false;
            ScreenRecState.run(["toggle"]);
        }
    }

    PopupOpener {
        id: opener
        widget: root
        name: "screenrec"
        popup: ScreenRecPreview {
            anchorItem: root
            elapsed: root.elapsed
            onActionTaken: root.previewOpen = false
        }
    }
}
