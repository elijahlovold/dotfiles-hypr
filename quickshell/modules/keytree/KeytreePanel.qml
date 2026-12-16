pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.theme
import qs.modules.overlay
import qs.modules.bolt
import qs.modules.common
import qs.modules.gif
import qs.modules.imagepicker
import qs.modules.keybinds
import qs.modules.reticle
import qs.modules.screens
import "layouts/defaults.js" as Defaults

// QML/quickshell port of keytree's C++ KeyTreeModel + Main.qml. A modal
// OverlaySurface covering the focused screen (modules/overlay): while it's
// interactive the overlay host holds Exclusive keyboard focus, so Hyprland
// refuses focus to every window (follow_mouse, refocus on unmap, newly
// mapped apps) until it lets go - nothing has to notice focus loss and win
// it back. Dismissal is explicit instead: Escape, a launch, a click on
// `backdrop`, or another surface taking the keyboard. Emits `dismissed`
// once the close animation has played.
OverlaySurface {
    id: root

    required property string configName

    // Reject (Escape/back-at-root/outside click) and launch both go through
    // this instead of emitting `dismissed` directly, so the view's node
    // animations get a chance to play in reverse before the panel (and
    // everything in it) actually gets torn down by Keytree.qml's Loader.
    // Search mode has no entrance animation to reverse, so it still closes
    // immediately.
    property bool closing: false

    function requestClose() {
        if (root.closing)
            return;
        if (root.textMode) {
            root.dismissed();
            return;
        }
        root.closing = true;
        closeTimer.start();
    }

    // Cancel a close in progress and start over at the root level of
    // `configName`, keeping this surface rather than mapping a fresh one
    // over it while it unmaps. Clearing `closing`/`launched` makes it
    // `interactive` again, taking exclusive keyboard focus back.
    function reopen() {
        closeTimer.stop();
        root.launched = false;
        root.afterCloseCmd = "";
        root.afterCloseQuery = "";
        if (root.searchMode)
            root.exitSearch();
        if (root.promptMode)
            root.exitPrompt();
        // Before the level reset, so new node delegates animate in rather
        // than with the closing timings.
        root.closing = false;
        root.stack = [];
        root.backBolts = [];
        root.nav = { kind: "open", key: "" };
        root.current = root.virtualRoot;
        Qt.callLater(root.openingSwirl);
    }

    function dismiss() {
        root.requestClose();
    }

    Timer {
        id: closeTimer
        interval: root.view?.closeWaitMs ?? 0
        onTriggered: root.dismissed()
    }

    // Keyboard and input are dropped as soon as the menu starts closing,
    // so neither keys nor clicks are swallowed while the close animation
    // plays - and a launched app maps with nothing holding focus.
    readonly property bool interactive: !root.closing && !root.launched
    modal: root.interactive
    // Above the bar popups.
    z: 1

    // Set when a node/search result runs its command. Gives up keyboard
    // focus immediately (search mode skips the close animation, so this
    // can land without `closing`): an app that maps while the menu still
    // holds focus would otherwise open unfocused.
    property bool launched: false

    // In-process shell actions a node can name with `action:` instead of
    // spawning `qs ipc call ...`. Each is a call on that module's
    // singleton (its IpcHandler stays for external callers).
    readonly property var actions: ({
            "gif.toggle": () => Gif.toggle(),
            "imagepicker.toggle": () => ImagePicker.toggle(),
            "keybinds.toggle": () => Keybinds.toggle(),
            "reticle.toggle": () => ReticleStore.toggleVisible(),
            "reticle.edit": () => ReticleStore.toggleEditMode(),
            "screens.off": () => Screens.off()
        })

    // A node's cmd marked `after_close: true`, held until the close
    // animation has played and the panel is gone - Keytree.qml runs it on
    // dismiss. For commands that capture the screen (hyprpicker freezes a
    // screenshot of it), which would otherwise catch the menu mid-close.
    property string afterCloseCmd: ""

    // `query`: text typed into a prompt (see runPrompt), exported to the
    // command as KEYTREE_QUERY / KEYTREE_QUERY_URL.
    function launch(cmd, query) {
        root.launched = true;
        Quickshell.execDetached(root.launchArgs(cmd, query));
    }

    // The process that runs a node's cmd; also used by Keytree.qml's
    // after_close path. cmd rides in as $1 so its quoting can't break the
    // wrapper; $2/$3 are the prompt text raw and percent-encoded, empty
    // for an ordinary node. A missing binary (127) or any non-zero exit
    // raises a notification.
    function launchArgs(cmd, query) {
        const script = 'export KEYTREE_QUERY="$2" KEYTREE_QUERY_URL="$3"; sh -c "$1" || notify-send -a Keytree -u critical -t 5000 "Command failed" "exit $?: $1"';
        return ["sh", "-c", script, "keytree", cmd, query ?? "", encodeURIComponent(query ?? "")];
    }

    // Click-catcher for the rest of the screen: a press anywhere off the
    // menu closes it (what clicking outside did before). The view decides
    // what counts as on the menu, since fullscreen views cover everything.
    // Below contentItem, so presses on the menu itself only land here if
    // nothing in it took them - those are ignored.
    MouseArea {
        id: backdrop
        anchors.fill: parent
        enabled: root.interactive
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            const p = root.view ? mapToItem(root.view, mouse.x, mouse.y) : null;
            if (root.textMode ? contentItem.contains(mapToItem(contentItem, mouse.x, mouse.y)) : p && root.view.menuContains(p.x, p.y))
                mouse.accepted = false;
            else
                root.requestClose();
        }
    }

    // No manual DPI scaling here - unlike the original X11 app, Hyprland's
    // per-monitor `scale` (see hypr/hyprland/monitors.lua) already scales
    // this surface's logical pixels automatically. fontScale/nodeScale here
    // are purely the config-driven knobs (KeytreeConfig.layout.*).
    readonly property real fontScale: root.layoutConfig.fontScale
    readonly property real nodeScale: root.layoutConfig.nodeScale
    // KeytreeConfig.layout over the built-in defaults (layouts/defaults.js).
    readonly property var layoutConfig: Defaults.merge(KeytreeConfig.layout)

    // ── Tree navigation (mirrors KeyTreeModel) ────────────────────────────────
    readonly property var virtualRoot: ({
        label: "",
        children: KeytreeConfig.trees[root.configName] ?? {}
    })
    property var current: root.virtualRoot
    property var stack: []
    // How the current level was reached, for the view's transition:
    // { kind: "open" | "enter" | "back", key }. Set before `current`.
    property var nav: ({ kind: "open", key: "" })
    // Parallel to stack: each entry bolt's channel, reversed, so going back
    // runs the same path from that folder's node to the center (null if no
    // bolt was drawn going in).
    property var backBolts: []

    readonly property var currentChildren: root.current.children ?? {}
    readonly property string currentLabel: root.current.label ?? ""
    readonly property bool atRoot: root.stack.length === 0

    readonly property var items: {
        const list = [];
        const children = root.currentChildren;
        for (const key in children) {
            const node = children[key];
            list.push({
                key: key,
                label: node.label ?? "",
                icon: (node.icon ?? "").slice(0, 5),
                isLeaf: !node.children
            });
        }
        return list;
    }

    // `shift`: run the node's optional `shift_cmd` instead of `cmd`; for a
    // `popup` node it docks the popup on the bar instead of floating it.
    function pressKey(key, shift) {
        if (!key)
            return;
        const k = key.toLowerCase();
        const node = root.currentChildren[k];
        if (!node)
            return;
        if (node.children) {
            // Aim at the picked node before the level swaps out from under it.
            const picked = root.menuPoint(root.view.nodeFinalCenter(root.items.findIndex(it => it.key === k)));
            root.stack = [...root.stack, root.current];
            root.nav = { kind: "enter", key: k };
            root.current = node;
            const struck = picked && root.menuBolt("enter", root.menuPoint(root.view.center), picked);
            root.backBolts = [...root.backBolts, struck ? menuBoltItem.geometry(true) : null];
        } else if (node.cmd || node.shift_cmd || node.popup || node.action) {
            const cmd = (shift && node.shift_cmd) || node.cmd;
            if (!cmd && !node.popup && !node.action)
                return;
            // The picked node becomes the origin of the next bolt (bar
            // popup / app window opening) - see modules/bolt/Bolts.qml.
            const p = root.view.nodeCenter(k);
            if (p)
                Bolts.setOrigin(Qt.point(p.x + root.screen.x, p.y + root.screen.y));
            // Bar popups are summoned in-process rather than round-tripping
            // through `qs ipc`, so the bolt leaves the node immediately.
            if (node.popup) {
                BarPopups.summon(node.popup, !shift);
            } else if (node.action) {
                // Same early focus hand-off as launch(): these open or
                // blank things that must not map under a menu holding focus.
                root.launched = true;
                const run = root.actions[node.action];
                if (run)
                    run();
                else
                    Quickshell.execDetached(["notify-send", "-a", "Keytree", "-u", "critical", "-t", "5000", "Unknown action", node.action]);
            } else if (root.hasPlaceholder(cmd)) {
                // Asks for text first; runPrompt() finishes the launch.
                // History is per prompt: menu path, plus "+shift" when it's
                // the shift_cmd asking. `history: false` keeps none.
                const historyKey = node.history === false ? "" : [root.configName, ...root.currentPath(), k].join("/") + (shift && node.shift_cmd ? "+shift" : "");
                root.enterPrompt(node, cmd, historyKey);
                return;
            } else if (node.after_close) {
                root.launched = true;
                root.afterCloseCmd = cmd;
            } else
                root.launch(cmd);
            root.requestClose();
        }
    }

    // Keys from the root to the current level, e.g. ["b"] in Bookmarks/.
    function currentPath() {
        const levels = [...root.stack, root.current];
        const path = [];
        for (let i = 0; i + 1 < levels.length; i++) {
            const children = levels[i].children ?? {};
            path.push(Object.keys(children).find(key => children[key] === levels[i + 1]) ?? "");
        }
        return path;
    }

    function back() {
        if (root.stack.length > 0) {
            const parent = root.stack[root.stack.length - 1];
            root.nav = { kind: "back", key: Object.keys(parent.children).find(k => parent.children[k] === root.current) ?? "" };
            root.current = parent;
            root.stack = root.stack.slice(0, -1);
            const replay = root.backBolts[root.backBolts.length - 1];
            root.backBolts = root.backBolts.slice(0, -1);
            if (replay) {
                root.menuBolt("back", null, null, replay);
                return;
            }
            // No entry bolt to retrace: from a random node of the parent
            // level, deferred so its nodes exist to start from.
            Qt.callLater(() => {
                const from = root.menuPoint(root.view.nodeFinalCenter(Math.floor(Math.random() * root.items.length)));
                if (from)
                    root.menuBolt("back", from, root.menuPoint(root.view.center));
            });
        } else {
            root.requestClose();
        }
    }

    // ── Lightning (see modules/bolt, BoltConfig.keytree) ──────────────────────
    // Drawn by a BoltItem inside this window, so it's always above the menu.
    // View points are mapped into menuBoltItem's center-relative frame as
    // they're read, before any level change can resize contentItem.
    function menuPoint(p) {
        return p && root.view ? root.view.mapToItem(menuBoltItem, p.x, p.y) : null;
    }

    // Whether it struck. `replay`: a channel from menuBoltItem.geometry().
    function menuBolt(kind, from, to, replay) {
        if (root.closing || root.textMode || !Bolts.active("keytree") || !BoltConfig.keytree[kind])
            return false;
        if (kind === "swirl")
            menuBoltItem.strike({ path: Bolts.spiralPath(from, to, BoltConfig.keytree.swirlTurns), style: BoltConfig.styles.swirl });
        else if (replay)
            menuBoltItem.strike({ replay: replay, style: BoltConfig.styles.keytree });
        else
            menuBoltItem.strike({ from: from, to: to, style: BoltConfig.styles.keytree });
        return true;
    }

    function openingSwirl() {
        const target = root.view ? root.menuPoint(root.view.nodeFinalCenter(Math.floor(Math.random() * root.items.length))) : null;
        if (target)
            root.menuBolt("swirl", root.menuPoint(root.view.center), target);
    }

    // ── View ──────────────────────────────────────────────────────────────────
    // layoutConfig.type picks how levels are shown; every view is a
    // KeytreeView (see KeytreeView.qml for the contract). Unknown types fall
    // back to the ring.
    readonly property var views: ({
        ring: ringView,
        hex: hexView,
        hang: hangView,
        tree: treeView
    })
    Component { id: ringView; RingView {} }
    Component { id: hexView; HexView {} }
    Component { id: hangView; HangView {} }
    Component { id: treeView; BranchView {} }

    readonly property KeytreeView view: viewLoader.item

    // Square views get a centered box of their preferred size; fullscreen
    // ones the whole surface.
    readonly property bool fullscreenView: root.view?.fullscreen ?? false
    readonly property real winSize: Math.round(root.view?.preferredSize ?? 540)

    // ── Search mode ───────────────────────────────────────────────────────────
    // "apps": desktop entries, shown with their icons ("/").
    // "bins": raw executables on PATH, scanned once on demand (mirrors
    // KeyTreeModel's PATH-scan search) ("?").
    // Results are { label, icon, entry } (apps) or { label, cmd } (bins).
    readonly property int maxSearchResults: 10

    property bool searchMode: false
    property string searchKind: "apps"
    property string searchText: ""
    property int searchSelection: 0
    property var searchResults: []
    property var allBins: []
    property bool binsReady: false

    // Prefix matches first, then substring matches; `text(item)` is what
    // the query is matched against.
    function rank(items, query, text) {
        if (query.length === 0)
            return items;
        const prefix = [];
        const substr = [];
        for (const it of items) {
            const t = text(it).toLowerCase();
            if (t.startsWith(query))
                prefix.push(it);
            else if (t.includes(query))
                substr.push(it);
        }
        return prefix.concat(substr);
    }

    function updateSearchResults() {
        const query = root.searchText.toLowerCase();
        let results;
        if (root.searchKind === "apps") {
            const apps = DesktopEntries.applications.values.filter(e => !e.noDisplay).sort((a, b) => a.name.localeCompare(b.name));
            // Name first; failing that, the generic name ("Web Browser").
            const byName = root.rank(apps, query, e => e.name);
            const byGeneric = root.rank(apps.filter(e => !byName.includes(e)), query, e => e.genericName ?? "");
            results = byName.concat(byGeneric).slice(0, root.maxSearchResults).map(e => ({
                        label: e.name,
                        icon: Quickshell.iconPath(e.icon, "application-x-executable"),
                        entry: e
                    }));
        } else {
            results = root.rank(root.allBins, query, b => b).slice(0, root.maxSearchResults).map(b => ({
                        label: b,
                        cmd: b
                    }));
        }
        root.searchResults = results;
        root.searchSelection = 0;
    }

    // The entry list loads asynchronously on first use; refresh once it lands.
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            if (root.searchMode && root.searchKind === "apps")
                root.updateSearchResults();
        }
    }

    function enterSearch(kind) {
        root.searchKind = kind;
        root.searchMode = true;
        root.searchText = "";
        if (kind === "bins" && !root.binsReady) {
            root.searchResults = [];
            pathScanProc.running = true;
        } else {
            root.updateSearchResults();
        }
    }

    function exitSearch() {
        root.searchMode = false;
        root.searchText = "";
        root.searchResults = [];
        root.searchSelection = 0;
    }

    function appendSearch(ch) {
        root.searchText += ch;
        root.updateSearchResults();
    }

    function backspaceSearch() {
        if (root.searchText.length === 0) {
            root.exitSearch();
            return;
        }
        root.searchText = root.searchText.slice(0, -1);
        root.updateSearchResults();
    }

    function navigateSearch(delta) {
        const n = root.searchResults.length;
        if (n === 0)
            return;
        root.searchSelection = ((root.searchSelection + delta) % n + n) % n;
    }

    function confirmSearch() {
        if (root.searchSelection < root.searchResults.length) {
            const r = root.searchResults[root.searchSelection];
            if (r.entry) {
                root.launched = true;
                if (r.entry.runInTerminal)
                    Quickshell.execDetached(["alacritty", "-e", ...r.entry.command]);
                else
                    r.entry.execute();
            } else {
                root.launch(r.cmd);
            }
            root.requestClose();
        }
    }

    // Scan PATH once, in the background, the first time "?" search is
    // entered (the default "/" search doesn't need it).
    Process {
        id: pathScanProc
        command: ["bash", "-c", 'IFS=: read -ra dirs <<< "$PATH"; for d in "${dirs[@]}"; do [ -d "$d" ] || continue; find "$d" -maxdepth 1 -not -type d -perm /111 -printf "%f\\n" 2>/dev/null; done | grep -v "^\\." | sort -u']
        stdout: StdioCollector {
            id: pathScanCollector
            onStreamFinished: {
                root.allBins = pathScanCollector.text.split("\n").filter(s => s.length > 0);
                root.binsReady = true;
                if (root.searchMode)
                    root.updateSearchResults();
            }
        }
    }

    // ── Prompt mode ───────────────────────────────────────────────────────────
    // A cmd/shift_cmd containing `{{query}}` asks for a line of text before
    // it runs, e.g.
    //   cmd: "firefox --new-window https://github.com/{{query}}"
    //   shift_cmd: "firefox --new-window 'https://github.com/search?q='{{query:url}}"
    // {{query}} is the text as typed; {{query:url}} is percent-encoded, for
    // search terms inside a URL (spaces, &, #, ...). Double braces collide
    // with neither URLs (braces aren't legal in one) nor sh (no brace
    // expansion without a comma or `..`). Each placeholder becomes
    // "$KEYTREE_QUERY" / "$KEYTREE_QUERY_URL", so the text is never parsed
    // as shell - but that means a placeholder must not sit inside single
    // quotes; leave it bare or inside double quotes.
    readonly property var placeholders: ({
        "{{query}}": '"$KEYTREE_QUERY"',
        "{{query:url}}": '"$KEYTREE_QUERY_URL"'
    })

    function hasPlaceholder(cmd) {
        return !!cmd && Object.keys(root.placeholders).some(p => cmd.includes(p));
    }

    property bool promptMode: false
    property var promptNode: null
    property string promptCmd: ""
    property string promptText: ""
    // PromptHistory list for this prompt; empty with `history: false`.
    property string promptHistoryKey: ""
    // Past entries matching what was typed (see PromptHistory.suggest),
    // and the highlighted one - -1 for none, when Enter runs the input.
    // Filtered on promptFilter, not promptText: text Tab fills in doesn't
    // re-filter, so the list holds still while Tab cycles through it.
    property string promptFilter: ""
    property bool completing: false
    onPromptTextChanged: {
        if (!root.completing)
            root.promptFilter = root.promptText;
    }
    readonly property var promptSuggestions: root.promptMode && root.promptHistoryKey ? PromptHistory.suggest(root.promptHistoryKey, root.promptFilter) : []
    property int promptSelection: -1
    onPromptSuggestionsChanged: root.promptSelection = -1

    // Tab: fill in the next entry - the highlighted one first if the input
    // doesn't read it yet - so repeated Tabs cycle through the list.
    function completePrompt() {
        const list = root.promptSuggestions;
        if (list.length === 0)
            return;
        let i = Math.max(0, root.promptSelection);
        if (list[i] === root.promptText)
            i = (i + 1) % list.length;
        root.completing = true;
        root.promptText = list[i];
        root.completing = false;
        root.promptSelection = i;
    }

    function navigatePrompt(delta) {
        const n = root.promptSuggestions.length;
        if (n === 0)
            return;
        // From no highlight, Down goes to the first entry and Up to the last.
        const from = root.promptSelection < 0 ? (delta > 0 ? -1 : n) : root.promptSelection;
        root.promptSelection = ((from + delta) % n + n) % n;
    }

    function forgetPromptSelection() {
        if (root.promptSelection < 0)
            return;
        PromptHistory.forget(root.promptHistoryKey, root.promptSuggestions[root.promptSelection]);
    }

    readonly property bool textMode: root.searchMode || root.promptMode

    function enterPrompt(node, cmd, historyKey) {
        root.promptNode = node;
        root.promptCmd = cmd;
        root.promptHistoryKey = historyKey;
        root.promptText = "";
        root.promptFilter = "";
        root.promptSelection = -1;
        root.promptMode = true;
    }

    function exitPrompt() {
        root.promptMode = false;
        root.promptNode = null;
        root.promptCmd = "";
        root.promptHistoryKey = "";
        root.promptText = "";
        root.promptSelection = -1;
    }

    function runPrompt() {
        // A highlighted entry runs as is; otherwise the typed text.
        const query = root.promptSelection >= 0 ? root.promptSuggestions[root.promptSelection] : root.promptText;
        if (query.trim().length === 0)
            return;
        const historyKey = root.promptHistoryKey;
        let cmd = root.promptCmd;
        for (const p in root.placeholders)
            cmd = cmd.split(p).join(root.placeholders[p]);
        if (root.promptNode?.after_close) {
            root.launched = true;
            root.afterCloseCmd = cmd;
            root.afterCloseQuery = query;
        } else {
            root.launch(cmd, query);
        }
        // After the launch, so the file write never delays it.
        if (historyKey)
            Qt.callLater(() => PromptHistory.record(historyKey, query));
        root.requestClose();
    }

    // Prompt text for afterCloseCmd.
    property string afterCloseQuery: ""

    // ── Key hints (help key, see KeyHelp) ─────────────────────────────────────
    function keyLabel(binding) {
        return binding === "Escape" ? "esc" : binding === "Backspace" ? "⌫" : binding === "Tab" ? "tab" : binding;
    }
    readonly property var keyHints: {
        const kb = KeytreeConfig.keybindings, back = root.keyLabel(kb.back);
        if (root.promptMode)
            return [
                { key: "⏎", label: "run" }, { key: "tab", label: "complete" }, { key: "↑/↓", label: "suggestions" },
                { key: "⇧del", label: "forget" }, { key: "^u/^w", label: "clear/word" }, { key: "^v", label: "paste" },
                { key: back, label: "cancel" }
            ];
        if (root.searchMode)
            return [{ key: "type", label: "search" }, { key: "↑/↓", label: "move" }, { key: "⏎", label: "open" }, { key: back, label: "cancel" }];
        return [
            { key: "letter", label: "pick" }, { key: "⇧letter", label: "alt command" },
            { key: root.keyLabel(kb.search), label: "search apps" }, { key: root.keyLabel(kb.searchBins), label: "search PATH" },
            { key: back, label: "back" }, { key: root.keyLabel(kb.quit), label: "quit" }
        ];
    }

    KeyHintsPill {
        z: 10
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 48
        anchors.horizontalCenter: parent.horizontalCenter
        maxWidth: Math.min(900, parent.width - 80)
        hints: root.keyHints
        // The help key only toggles outside text entry, and not where it's
        // one of keytree's own bindings (searchBins is "?" by default).
        showToggle: !root.searchMode && !root.promptMode
                    && !Object.values(KeytreeConfig.keybindings).includes(KeyHelp.key)
    }

    // ── Input + view hosting (mirrors Main.qml) ───────────────────────────────
    Item {
        id: contentItem
        anchors.centerIn: parent
        width: root.fullscreenView ? root.width : root.winSize
        height: root.fullscreenView ? root.height : root.winSize
        focus: true

        // Circular tint behind the content. Derived from Theme.groupBg's own RGB (own alpha discarded, tint
        // alpha set here instead) rather than a dedicated Theme property -
        // groupBg is a plain QML binding computed from the wallust palette,
        // so it follows palette changes without a palette entry of its own.
        //
        // A radial gradient (center -> fully transparent edge) painted via
        // Canvas rather than Rectangle.gradient, which in QtQuick is
        // linear-only - no built-in radial gradient primitive. Sized larger
        // than contentItem (parent here) so the fade bleeds out past the
        // outermost node bubbles instead of stopping flush at their edge;
        // this is purely a visual halo - backdrop's click-outside test stays
        // tied to the view's own tighter bounds.
        Canvas {
            id: haloCanvas
            // Only views that sit in a centered disc want it.
            visible: root.view?.halo ?? false
            anchors.centerIn: parent
            readonly property real haloRadius: parent.width * 0.8
            width: haloRadius * 2
            height: haloRadius * 2

            // Scaled via a transform, not by redrawing at a different pixel
            // size - a radial gradient scales losslessly, so this is a free
            // GPU transform instead of an extra Canvas rasterization pass.
            // One shot, not replayed per submenu navigation like the nodes/
            // connectors - a steady backdrop while individual levels refresh
            // reads calmer than the whole halo pulsing on every keystroke.
            property real haloScale: 0
            scale: haloScale

            Behavior on haloScale {
                SequentialAnimation {
                    // Same center-first lead-in as the nodes/connector lines.
                    PauseAnimation {
                        duration: root.closing ? (root.view?.centerAnimDuration ?? 0) : 0
                    }
                    NumberAnimation {
                        duration: root.view?.totalAnimMs ?? 300
                        easing.type: root.closing ? Easing.InCubic : Easing.OutBack
                    }
                }
            }

            Component.onCompleted: haloCanvas.haloScale = 1

            Connections {
                target: root
                function onClosingChanged() {
                    haloCanvas.haloScale = root.closing ? 0 : 1;
                }
            }

            property color haloColor: Theme.groupBg
            onHaloColorChanged: requestPaint()
            onHaloRadiusChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const r = haloRadius;
                const gradient = ctx.createRadialGradient(r, r, 0, r, r, r);
                gradient.addColorStop(0, Qt.rgba(haloColor.r, haloColor.g, haloColor.b, 1));
                gradient.addColorStop(1, Qt.rgba(haloColor.r, haloColor.g, haloColor.b, 0));
                ctx.fillStyle = gradient;
                ctx.beginPath();
                ctx.arc(r, r, r, 0, Math.PI * 2);
                ctx.fill();
            }
        }

        function keyMatches(event, binding) {
            switch (binding) {
            case "Escape":
            case "Esc":
                return event.key === Qt.Key_Escape;
            case "Return":
            case "Enter":
                return event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
            case "Backspace":
                return event.key === Qt.Key_Backspace;
            case "Tab":
                return event.key === Qt.Key_Tab;
            default:
                return binding.length === 1 && event.text === binding;
            }
        }

        Keys.onPressed: event => {
            const kb = KeytreeConfig.keybindings;
            if (root.promptMode) {
                const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                if (contentItem.keyMatches(event, kb.back))
                    root.exitPrompt();
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.runPrompt();
                else if (event.key === Qt.Key_Tab)
                    root.completePrompt();
                else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N))
                    root.navigatePrompt(1);
                else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P))
                    root.navigatePrompt(-1);
                else if (event.key === Qt.Key_Delete && (event.modifiers & Qt.ShiftModifier))
                    root.forgetPromptSelection();
                else if (event.key === Qt.Key_Backspace)
                    root.promptText = ctrl ? root.promptText.replace(/\S*\s*$/, "") : root.promptText.slice(0, -1);
                else if (ctrl && event.key === Qt.Key_U)
                    root.promptText = "";
                else if (ctrl && event.key === Qt.Key_W)
                    root.promptText = root.promptText.replace(/\S*\s*$/, "");
                else if (ctrl && event.key === Qt.Key_V)
                    root.promptText += (Quickshell.clipboardText ?? "").replace(/[\r\n]+/g, " ");
                else if (!ctrl && event.text.length > 0 && event.text.charCodeAt(0) >= 32)
                    root.promptText += event.text;
                event.accepted = true;
                return;
            }
            if (root.searchMode) {
                if (contentItem.keyMatches(event, kb.back))
                    root.exitSearch();
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    root.confirmSearch();
                else if (event.key === Qt.Key_Backspace)
                    root.backspaceSearch();
                else if (event.key === Qt.Key_Up)
                    root.navigateSearch(-1);
                else if (event.key === Qt.Key_Down)
                    root.navigateSearch(1);
                else if (event.text.length > 0)
                    root.appendSearch(event.text);
                event.accepted = true;
                return;
            }

            if (contentItem.keyMatches(event, kb.quit)) {
                root.requestClose();
                event.accepted = true;
                return;
            }
            if (contentItem.keyMatches(event, kb.back)) {
                root.back();
                event.accepted = true;
                return;
            }
            if (contentItem.keyMatches(event, kb.search)) {
                root.enterSearch("apps");
                event.accepted = true;
                return;
            }
            if (contentItem.keyMatches(event, kb.searchBins)) {
                root.enterSearch("bins");
                event.accepted = true;
                return;
            }
            // Help key (ShellKeys.help) - unless this level binds it.
            if (KeyHelp.matches(event) && !root.currentChildren[event.text.toLowerCase()]) {
                KeyHelp.toggle();
                event.accepted = true;
                return;
            }
            if (event.text.length > 0) {
                root.pressKey(event.text, (event.modifiers & Qt.ShiftModifier) !== 0);
                event.accepted = true;
            }
        }

        Loader {
            id: viewLoader
            anchors.fill: parent
            visible: !root.textMode
            sourceComponent: root.views[root.layoutConfig.type] ?? ringView
            onLoaded: {
                // Sizes and config first, then the level: views lay out
                // as soon as `items` arrives.
                const bind = {
                    layoutConfig: () => root.layoutConfig,
                    spokes: () => KeytreeConfig.spokes,
                    fontScale: () => root.fontScale,
                    nodeScale: () => root.nodeScale,
                    closing: () => root.closing,
                    centerLabel: () => root.currentLabel,
                    atRoot: () => root.atRoot,
                    nav: () => root.nav,
                    items: () => root.items
                };
                for (const name in bind)
                    item[name] = Qt.binding(bind[name]);
            }
        }

        SearchView {
            fontScale: root.fontScale
            searchText: root.searchText
            searchResults: root.searchResults
            prompt: root.searchKind === "apps" ? "/" : "?"
            searchSelection: root.searchSelection
            visible: root.searchMode
        }

        PromptView {
            fontScale: root.fontScale
            title: root.promptNode?.label ?? ""
            icon: root.promptNode?.icon ?? ""
            text: root.promptText
            suggestions: root.promptSuggestions
            selection: root.promptSelection
            visible: root.promptMode
        }
    }

    // Fixed-size and centered on the window, like contentItem - so bolt
    // points are effectively relative to the menu's center. That holds no
    // matter when the layer surface gets its real size from the compositor
    // (it isn't known yet when the opening swirl is computed) or how
    // contentItem resizes between levels.
    BoltItem {
        id: menuBoltItem
        anchors.centerIn: parent
        width: 4000
        height: 4000
        visible: !root.textMode
    }

    // Placed on its screen's overlay host (OverlaySurface).
    onHostChanged: {
        // host.screen, not `screen`: that binding may not have caught up yet.
        const s = root.host?.screen;
        if (!s)
            return;
        // Start the pointer on the menu's center so it's ready for mouse
        // use. Cosmetic only - focus doesn't depend on where the cursor is.
        Quickshell.execDetached(["hyprctl", "dispatch", "movecursor",
            String(Math.round(s.x + s.width / 2)),
            String(Math.round(s.y + s.height / 2))]);
        // After the first frame's layout, so the nodes it aims at exist.
        Qt.callLater(root.openingSwirl);
    }
}
