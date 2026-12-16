-- Hold-to-talk dictation (keybinds.lua: dictate.bind(mods, key)). Pressing
-- the chord starts scripts/hypr-dictate recording, letting go of the key
-- stops it; the script then transcribes with Phonon-2 and types or copies
-- the text.
--
-- Ending on the key's release: a release bind alone sometimes never fires,
-- which left the recording running until the next press. So while
-- recording, the same tick that samples the cursor also checks
-- hl.is_key_down(key) - a level check, which can't be missed the way an
-- edge can - and the release bind stays as the fast path.
--
-- is_key_down takes a single character or a keycode; any other string
-- ("Space") raises a runtime-error notification, pcall or not. Named keys
-- therefore go through KEYCODES, with both the XKB code (evdev + 8, what
-- input.keyboard.key reports) and the raw evdev code - the docs don't say
-- which is_key_down wants. The one reading as down at press time (when the
-- key is known to be held) is used; the other names a different key that
-- isn't held, so it can't match by accident. If neither reads as down,
-- only the release bind is used.
--
-- The orb around the cursor (quickshell/modules/dictate) is fed from here as
-- custom socket2 events, like bolt.lua: `dictate:start x y`, `dictate:move
-- x y`, `dictate:stop`. Hyprland has no cursor-motion event, so the cursor
-- is sampled every SAMPLE_MS while recording - the only polling, and only
-- then. Capped at MAX_MS (the script caps itself too).

local M = {}

local SAMPLE_MS = 16
local MAX_MS = 120000

-- Named keys -> { XKB keycode, evdev keycode }. Add a key here before
-- binding dictation to it.
local KEYCODES = {
    space = { 65, 57 },
    tab = { 23, 15 },
    ["return"] = { 36, 28 },
    grave = { 49, 41 },
}

local active = false
local timer = nil

local function emit(data)
    hl.dispatch(hl.dsp.event("dictate:" .. data))
end

local function cursor_xy()
    local p = hl.get_cursor_pos()
    if not p then
        return nil
    end
    return math.floor(p.x + 0.5), math.floor(p.y + 0.5)
end

-- The first of `names` (characters or keycodes) that hl.is_key_down
-- reports as held, or nil.
local function held_key(names)
    for _, name in ipairs(names) do
        local ok, down = pcall(hl.is_key_down, name)
        if ok and down then
            return name
        end
    end
    return nil
end

function M.stop()
    if not active then
        return
    end
    active = false
    hl.exec_cmd("hypr-dictate stop")
    pcall(function()
        if timer then
            timer:set_enabled(false)
            timer = nil
        end
        emit("stop")
    end)
end

local function start(names)
    if active then
        return
    end
    active = true
    hl.exec_cmd("hypr-dictate record")
    pcall(function()
        local key = held_key(names)
        local lx, ly = cursor_xy()
        if lx then
            emit(string.format("start %d %d", lx, ly))
        end
        local ticks = 0
        timer = hl.timer(function()
            pcall(function()
                ticks = ticks + 1
                if ticks * SAMPLE_MS > MAX_MS or (key and not hl.is_key_down(key)) then
                    M.stop()
                    return
                end
                local x, y = cursor_xy()
                if x and (x ~= lx or y ~= ly) then
                    lx, ly = x, y
                    emit(string.format("move %d %d", x, y))
                end
            end)
        end, { timeout = SAMPLE_MS, type = "repeat" })
    end)
end

-- Hold `mods + key` to dictate. `key` as in hl.bind ("Space", "B"); the
-- release is bound ignoring modifiers, so letting go of the mods first
-- still ends it, and non_consuming, so typing the key is untouched.
function M.bind(mods, key)
    local names = #key == 1 and { key:lower() } or KEYCODES[key:lower()] or {}
    hl.bind(mods .. " + " .. key, function()
        start(names)
    end)
    hl.bind(key, M.stop, { release = true, ignore_mods = true, non_consuming = true })
end

return M
