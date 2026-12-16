pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.theme
import qs.modules.overlay

// Agent list, opened from Agents.qml (or Super+P a). One row per running
// agent - most recent state change first, so Super+P a Enter jumps to the
// agent that just finished or started waiting - with its name, how long it's been in that state, what it's waiting for and where
// it runs. Clicking a row (or j/k + Enter) focuses that agent's terminal.
PillPopup {
    id: popup

    cardWidth: card.width
    cardHeight: card.height

    readonly property int maxListHeight: 420
    readonly property var sorted: AgentsState.agents.slice().sort((a, b) => b.since - a.since)

    // Ages tick while the popup is up (it's created fresh on every open).
    property double now: Date.now()
    // The keyboard cursor follows an agent, not a row: `sorted` re-sorts on
    // every snapshot. Nothing picked (or the agent gone) = the top row.
    property string cursorId: ""
    readonly property int cursor: Math.max(0, popup.sorted.findIndex(a => a.id === popup.cursorId))
    onSortedChanged: {
        if (popup.cursorId && !popup.sorted.some(a => a.id === popup.cursorId))
            popup.cursorId = "";
    }

    function stateColor(state) {
        return state === "needs_input" ? Theme.accent : state === "working" ? Theme.text : Theme.dimText;
    }

    function stateLabel(agent) {
        switch (agent.state) {
        case "needs_input":
            return "waiting" + (agent.detail ? ": " + agent.detail : "");
        case "working":
            return "working";
        case "idle":
            return "idle";
        default:
            return agent.rawState || "unknown";
        }
    }

    function moveCursor(index) {
        const i = Math.max(0, Math.min(popup.sorted.length - 1, index));
        popup.cursorId = popup.sorted[i]?.id ?? "";
        list.positionViewAtIndex(i, ListView.Contain);
    }

    function activate(agent) {
        popup.close();
        AgentsState.focus(agent);
    }

    // Listed under the card while key hints are on (see KeyHelp).
    keyHints: [{ key: "j/k", label: "move" }, { key: "⏎", label: "focus" }]

    onVimAction: (name, count) => {
        switch (name) {
        case "down":
            popup.moveCursor(popup.cursor + count);
            break;
        case "up":
            popup.moveCursor(popup.cursor - count);
            break;
        case "top":
            popup.moveCursor(0);
            break;
        case "bottom":
            popup.moveCursor(popup.sorted.length - 1);
            break;
        case "select":
            if (popup.sorted[popup.cursor])
                popup.activate(popup.sorted[popup.cursor]);
            break;
        }
    }

    Timer {
        interval: 15000
        running: true
        repeat: true
        onTriggered: popup.now = Date.now()
    }

    Item {
        id: card
        width: 380
        height: header.height + 12 + (list.count > 0 ? Math.min(list.contentHeight, popup.maxListHeight) : empty.height) + 32

        Row {
            id: header
            x: 16
            y: 16
            width: parent.width - 32
            spacing: 8

            Text {
                id: title
                text: "Agents"
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
            }

            Text {
                anchors.baseline: title.baseline
                text: [AgentsState.needsInputCount > 0 ? AgentsState.needsInputCount + " waiting" : "", AgentsState.workingCount > 0 ? AgentsState.workingCount + " working" : "", AgentsState.idleCount > 0 ? AgentsState.idleCount + " idle" : ""].filter(s => s).join(" · ")
                color: Theme.dimText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 3
            }
        }

        Text {
            id: empty
            visible: list.count === 0
            x: 16
            y: header.y + header.height + 12
            height: 28
            verticalAlignment: Text.AlignVCenter
            text: "No agents running"
            color: Theme.dimText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 1
        }

        ListView {
            id: list
            visible: count > 0
            x: 10
            y: header.y + header.height + 12
            width: parent.width - 20
            height: Math.min(contentHeight, popup.maxListHeight)
            spacing: 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: popup.sorted

            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index

                width: list.width
                height: col.height + 12
                radius: 6
                color: rowMa.containsMouse || (popup.keyboardActive && popup.cursor === row.index) ? Theme.hoverBg : "transparent"

                Rectangle {
                    id: dot
                    x: 8
                    y: 6 + (nameText.height - height) / 2
                    width: 8
                    height: 8
                    radius: 4
                    color: popup.stateColor(row.modelData.state)
                    opacity: row.modelData.state === "idle" ? 0.6 : 1
                }

                Column {
                    id: col
                    x: dot.x + dot.width + 10
                    y: 6
                    width: row.width - x - 8
                    spacing: 1

                    Item {
                        width: parent.width
                        height: nameText.height

                        Text {
                            id: nameText
                            width: parent.width - age.width - 8
                            text: row.modelData.name
                            elide: Text.ElideRight
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 1
                            font.bold: row.modelData.state === "needs_input"
                        }

                        Text {
                            id: age
                            anchors.right: parent.right
                            anchors.baseline: nameText.baseline
                            text: row.modelData.since > 0 ? AgentsState.formatDuration(popup.now - row.modelData.since, true) : ""
                            color: Theme.dimText
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 3
                        }
                    }

                    Text {
                        width: parent.width
                        text: popup.stateLabel(row.modelData) + "  ·  " + AgentsState.shortPath(row.modelData.cwd)
                        elide: Text.ElideMiddle
                        color: row.modelData.state === "needs_input" ? Theme.accent : Theme.dimText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 3
                    }
                }

                MouseArea {
                    id: rowMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: row.modelData.hostPid ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: popup.activate(row.modelData)
                }
            }
        }
    }
}
