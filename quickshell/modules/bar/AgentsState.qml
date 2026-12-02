pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// AI coding agents (Claude Code CLIs, each in its own bwrap sandbox) from
// scripts/hypr-agents, which reads the per-session status files the CLIs
// keep and prints a snapshot line whenever one changes - event-driven, no
// polling. Records are harness-neutral:
//   {id, harness, name, cwd, state, rawState, detail, since, startedAt, hostPid}
// with state one of working | needs_input | idle | unknown.
//
// Also owns the notifications: one when an agent starts waiting on you
// (permission prompt, question), one when a turn that worked a while ends.
// Each runs as `hypr-agents notify`, which skips it while that agent's
// terminal is focused, focuses the terminal from the notification's Focus
// action, and withdraws it when we close its stdin - which we do as soon as
// the agent moves on, so answered prompts don't pile up.
// Singleton so every bar shares one watcher and notifications aren't
// doubled per monitor.
Singleton {
    id: root

    // ── Config ───────────────────────────────────────────────────────────
    // Host path of the sandboxes' ~/.claude/sessions (their $HOME is the
    // host's ~/claude).
    readonly property string sessionsDir: Quickshell.env("HOME") + "/claude/.claude/sessions"
    readonly property bool notifyNeedsInput: true
    readonly property bool notifyDone: true
    // Turns shorter than this don't earn a "done" notification.
    readonly property int doneMinWorkMs: 20000
    readonly property var appNames: ({
            "claude-code": "Claude Code"
        })

    // ── State ────────────────────────────────────────────────────────────
    property var agents: []
    readonly property int needsInputCount: root.agents.filter(a => a.state === "needs_input").length
    readonly property int workingCount: root.agents.filter(a => a.state === "working").length
    readonly property int idleCount: root.agents.filter(a => a.state === "idle" || a.state === "unknown").length

    // id -> {state, workStart} from the previous snapshot; null until the
    // first one, so a shell reload doesn't replay notifications.
    property var _prev: null
    // id -> {state, proc} for the notification currently out per agent.
    property var _notes: ({})

    function focus(agent) {
        if (agent?.hostPid)
            Quickshell.execDetached(["hypr-agents", "focus", String(agent.hostPid)]);
    }

    function shortPath(p) {
        const home = Quickshell.env("HOME");
        return p.startsWith(home) ? "~" + p.slice(home.length) : p;
    }

    function formatDuration(ms) {
        const s = Math.max(0, Math.round(ms / 1000));
        if (s < 60)
            return s + "s";
        const m = Math.floor(s / 60);
        if (m < 60)
            return m + "m" + (s % 60 > 0 && m < 10 ? " " + (s % 60) + "s" : "");
        return Math.floor(m / 60) + "h " + (m % 60) + "m";
    }

    function _apply(snapshot) {
        const agents = snapshot.agents ?? [];
        const prev = root._prev;
        const next = {};
        for (const a of agents) {
            const p = prev?.[a.id];
            const busy = a.state === "working" || a.state === "needs_input";
            // A turn spans its permission prompts: working -> needs_input
            // -> working is one run of work.
            const workStart = busy ? (p && p.workStart !== null ? p.workStart : a.since) : null;
            next[a.id] = {
                state: a.state,
                workStart: workStart
            };
            // Whatever we notified about is over once the agent moves on.
            const note = root._notes[a.id];
            if (note && note.state !== a.state)
                root._withdraw(a.id);
            if (prev === null || p?.state === a.state)
                continue;
            if (a.state === "needs_input" && root.notifyNeedsInput) {
                root._notify(a, "critical", a.name + " needs input", [a.detail || "waiting", root.shortPath(a.cwd)].join(" · "));
            } else if (a.state === "idle" && p?.state === "working" && root.notifyDone && p.workStart !== null && a.since - p.workStart >= root.doneMinWorkMs) {
                root._notify(a, "normal", a.name + " finished", root.shortPath(a.cwd) + " · worked " + root.formatDuration(a.since - p.workStart));
            }
        }
        for (const id in root._notes)
            if (!next[id])
                root._withdraw(id);
        root._prev = next;
        root.agents = agents;
    }

    function _notify(agent, urgency, summary, body) {
        root._withdraw(agent.id);
        const proc = noteComponent.createObject(root, {
            command: ["hypr-agents", "notify", String(agent.hostPid ?? 0), root.appNames[agent.harness] ?? agent.harness, urgency, summary, body]
        });
        root._notes[agent.id] = {
            state: agent.state,
            proc: proc
        };
        proc.running = true;
    }

    function _withdraw(id) {
        const note = root._notes[id];
        if (!note)
            return;
        delete root._notes[id];
        // EOF tells hypr-agents to close the notification and exit (a no-op
        // if it already expired or was clicked).
        if (note.proc.running)
            note.proc.stdinEnabled = false;
        else
            note.proc.destroy();
    }

    Component {
        id: noteComponent
        Process {
            id: noteProc
            stdinEnabled: true
            onExited: {
                // Drop our handle if it's still the agent's current note.
                for (const id in root._notes)
                    if (root._notes[id].proc === noteProc)
                        delete root._notes[id];
                noteProc.destroy();
            }
        }
    }

    Process {
        id: watcher
        running: true
        command: ["hypr-agents", "watch", root.sessionsDir]
        stdout: SplitParser {
            onRead: line => {
                try {
                    root._apply(JSON.parse(line));
                } catch (e) {
                    console.warn("hypr-agents: bad snapshot:", e);
                }
            }
        }
        onExited: restartWatcher.start()
    }

    // The watcher shouldn't exit; if it does, bring it back. Its first
    // snapshot resyncs everything (notifications resume from there).
    Timer {
        id: restartWatcher
        interval: 2000
        onTriggered: watcher.running = true
    }
}
