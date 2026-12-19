hl.window_rule({
    name = "suppress-maximize-events",
    match = {
        class = ".*",
    },
    suppress_event = "maximize",
})

hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class = "^$",
        title = "^$",
        xwayland = true,
        float = true,
        fullscreen = false,
        pin = false,
    },
    no_focus = true,
})

hl.window_rule({
    name = "move-hyprland-run",
    match = {
        class = "hyprland-run",
    },
    move = "20 monitor_h-120",
    float = true,
})

-- Monolith Settings (Quickshell FloatingWindow): no size here, the window sizes itself from the monitor
hl.window_rule({
    name = "monolith-settings",
    match = {
        title = "^Monolith Settings$",
    },
    float = true,
    center = true,
})

-- Quickshell surfaces: the menus/toasts/OSD animate themselves in QML, so skip the compositor
-- animation (no double fade); blur only what is translucent.
-- Settings > Bar > "Blur" writes generated/shell-blur ("0" turns it off); missing file = blur on.
local function shellBlur()
    local f = io.open(os.getenv("HOME") .. "/.config/hypr/generated/shell-blur", "r")
    if not f then return true end
    local v = f:read("l")
    f:close()
    return v ~= "0"
end
local blur = shellBlur()

-- Not qs-frame (frame bar style): it is opaque but covers the whole screen, and Hyprland blurs the damaged part of
-- a layer's whole box, so its blur cost a full-screen pass on every frame anything animated under or over it (the
-- launcher, the wallpaper picker, windows) and showed nowhere.
hl.layer_rule({
    name = "qs-bar",
    match = { namespace = "^qs-(bar|widgets)$" },
    blur = blur,
    ignore_alpha = 0.2,
})

-- The capture overlay, its card and the editor (namespace qs-capture): no blur (the overlay shows the frozen
-- frame, the card's window covers the screen) and no open / close animation (the overlay must be gone at once
-- before a timed capture or a recording starts).
hl.layer_rule({
    name = "qs-capture",
    match = { namespace = "^qs-capture$" },
    no_anim = true,
})

hl.layer_rule({
    name = "qs-popups",
    match = { namespace = "^qs-(menu|toasts|osd|launcher|wallpaper|clipboard)$" },
    blur = blur,
    ignore_alpha = 0.3,
    no_anim = true,
})

-- Nautilus: translucent glass (gtk-4.0/gtk.css) over the wallpaper as it is, without blur
hl.window_rule({
    name = "nautilus-no-blur",
    match = { class = "^org\\.gnome\\.Nautilus$" },
    no_blur = true,
})
