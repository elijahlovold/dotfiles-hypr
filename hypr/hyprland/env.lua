hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- GPUs: RX 6600 (0000:03:00.0) drives the monitors and runs games; the
-- GTX 1060 is CUDA-only and kept out of the compositor and Vulkan/GL.
-- Each var is set only once its target exists, so a missing package or
-- udev rule falls back to defaults instead of breaking the session.
local function exists(p)
    local f = io.open(p, "r")
    if f then f:close() end
    return f ~= nil
end

-- /dev/dri/amd-card: udev symlink (by-path names contain ':', which
-- AQ_DRM_DEVICES uses as its separator).
if exists("/dev/dri/amd-card") then
    hl.env("AQ_DRM_DEVICES", "/dev/dri/amd-card")
end

local radv64 = "/usr/share/vulkan/icd.d/radeon_icd.x86_64.json"
local radv32 = "/usr/share/vulkan/icd.d/radeon_icd.i686.json"
if exists(radv64) then
    local icds = radv64
    if exists(radv32) then icds = icds .. ":" .. radv32 end
    hl.env("VK_DRIVER_FILES", icds) -- Vulkan (Proton/DXVK/VKD3D, gamescope) sees only RADV
    hl.env("__EGL_VENDOR_LIBRARY_FILENAMES", "/usr/share/glvnd/egl_vendor.d/50_mesa.json")
    hl.env("__GLX_VENDOR_LIBRARY_NAME", "mesa")
end

-- Virtual environment
hl.env("HYPRLAND_VENV", os.getenv("HOME") .. "/.local/state/quickshell/.venv")
