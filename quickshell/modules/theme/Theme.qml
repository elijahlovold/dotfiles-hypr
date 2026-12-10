pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Single shared style singleton for the whole shell (bar, keytree,
// imagepicker). Hand-authored and tracked - wallust never touches this
// file, it only supplies the palette (see the "Wallust palette" block).
// Everything past that block is a plain QML binding computed from it, so
// widgets never touch raw palette colors and stay in sync automatically.
Singleton {
    id: root

    // ---- Wallust palette ----
    // wallust (run by scripts/hypr-theme) writes
    // ~/.cache/quickshell/palette.json from the sibling
    // palette.json.template (copy it into wallust's templates dir). The hex
    // values in the adapter below are the tracked fallback, used until that
    // file exists or if it can't be parsed. FileView watches the file
    // (inotify, no polling), so a new palette applies live.
    readonly property color background: pal.background
    readonly property color foreground: pal.foreground
    readonly property color cursor: pal.cursor

    readonly property color color0: pal.color0
    readonly property color color1: pal.color1
    readonly property color color2: pal.color2
    readonly property color color3: pal.color3
    readonly property color color4: pal.color4
    readonly property color color5: pal.color5
    readonly property color color6: pal.color6
    readonly property color color7: pal.color7
    readonly property color color8: pal.color8
    readonly property color color9: pal.color9
    readonly property color color10: pal.color10
    readonly property color color11: pal.color11
    readonly property color color12: pal.color12
    readonly property color color13: pal.color13
    readonly property color color14: pal.color14
    readonly property color color15: pal.color15

    FileView {
        id: paletteFile
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/quickshell/palette.json"
        // Read on startup before anything paints (blockLoading makes the
        // text() below a synchronous read), so there's no flash of the
        // fallback colors.
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        Component.onCompleted: paletteFile.text()

        JsonAdapter {
            id: pal
            property color background: "#020308"
            property color foreground: "#96C4FF"
            property color cursor: "#72A6EE"
            property color color0: "#03060C"
            property color color1: "#3B4857"
            property color color2: "#3C4256"
            property color color3: "#3E4964"
            property color color4: "#436256"
            property color color5: "#567CB3"
            property color color6: "#5977BD"
            property color color7: "#86B3FF"
            property color color8: "#4575E0"
            property color color9: "#3C4D60"
            property color color10: "#3D455F"
            property color color11: "#404F72"
            property color color12: "#466F5E"
            property color color13: "#4D88DD"
            property color color14: "#5281ED"
            property color color15: "#BAD1F7"
        }
    }

    // ---- Static settings (not wallust-managed) ----
    readonly property string fontFamily: "FiraCode Nerd Font"
    readonly property int fontSize: 14
    readonly property int barHeight: 26 // note, the pill height is 22

    // ---- Semantic colors, derived from the palette above ----

    // Generic text - deliberately plain white rather than the wallust
    // foreground (which trends pale/tinted on muted palettes and reads worse
    // at small bar font sizes than true white does); color variety instead
    // lives in accents/glyphs/separator, not body text.
    readonly property color text: "#ffffff"
    readonly property color dimText: root.color8

    // Errors, failures, recording/clipping - a fixed red, since wallust
    // palettes are often too muted for any slot to read as an error.
    readonly property color error: "#ff4d4d"

    // Text colour for content drawn on top of an accent-filled badge (e.g.
    // the focused/urgent workspace chip text, the "today" cell in the
    // calendar popup) - tracks color0, distinct from the wallust
    // `background` special above even though they're the same value here.
    readonly property color onAccentText: root.color0

    // The single most saturated color in the palette - wallust's muted/pastel
    // palettes otherwise leave every color close to grayscale, so this is
    // the only one that reliably reads as "distinct" against them. Used for
    // the one primary highlight per widget (focused workspace, now-playing
    // indicator, calendar's "today", ImagePicker's selection ring) - NOT for
    // secondary/tertiary states, which stay on their own duller colors.
    readonly property color accent: root.color13

    // Bar workspaces
    readonly property color focusedWorkspace: root.accent
    readonly property color activeWorkspace: root.color5
    readonly property color inactiveWorkspace: root.color4
    readonly property color urgentWorkspace: root.color1

    // Pills (bar widget group containers) and popup/overlay chrome
    // (Calendar/Music/Stator previews, ImagePicker) - deliberately opaque-ish
    // rather than barely-there so they read clearly over any wallpaper.
    readonly property color pillBg: withAlpha(root.color0, 0.85)
    readonly property color pillBorder: withAlpha(root.foreground, 0.2)

    // Generic hover highlight (e.g. ImagePicker grid tiles)
    readonly property color hoverBg: withAlpha(root.foreground, 0.1)

    // Separator glyph between pill widgets
    readonly property color separator: root.color8

    // Keytree - executable (leaf) nodes
    readonly property color leafBg: withAlpha(root.color0, 0.8)
    readonly property color leafBorder: root.color12

    // Keytree - group/subtree nodes (slightly lighter bg than leaves, and a
    // neutral border, so the two node kinds stay visually distinct)
    readonly property color groupBg: withAlpha(lighten(root.color0, 0.08), 0.8)
    readonly property color groupBorder: root.color7

    // Keytree - text
    readonly property color keyText: root.color8
    readonly property color labelText: root.color15

    // Keytree - connectors
    readonly property color connector: root.color8
    readonly property color centerDot: root.color7

    // Keytree - search panel
    readonly property color searchBg: root.pillBg
    readonly property color searchBorder: root.color7
    readonly property color searchSelection: withAlpha(root.color7, 0.8)
    readonly property color searchText: root.color15

    function withAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    function lighten(c, amount) {
        return Qt.rgba(Math.min(c.r + amount, 1), Math.min(c.g + amount, 1), Math.min(c.b + amount, 1), c.a);
    }
}
