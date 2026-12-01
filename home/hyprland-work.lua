-- Réglages de la session Work portés depuis Niri.
local nested = os.getenv("WORK_HYPRLAND_NESTED") == "1"
local prism = "prism-ctl "
local dsp = hl.dsp
local workspacesPerMonitor = 9
local workspaceOffsets = { ["DP-3"] = 0, ["HDMI-A-3"] = workspacesPerMonitor }

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
if not nested then
    hl.monitor({ output = "DP-3", mode = "1920x1080@60", position = "0x0", scale = 1 })
    hl.monitor({ output = "HDMI-A-3", mode = "1920x1080@60", position = "1920x0", scale = 1 })
    for monitor, offset in pairs(workspaceOffsets) do
        for slot = 1, workspacesPerMonitor do
            hl.workspace_rule({
                workspace = tostring(offset + slot), monitor = monitor, default = slot == 1,
            })
        end
    end
end
hl.env("QT_QPA_PLATFORMTHEME", "qtengine")
hl.env("QT_STYLE_OVERRIDE", "Darkly")
hl.env("XCURSOR_THEME", "capitaine-cursors")
hl.env("XCURSOR_SIZE", "24")

hl.config({
    general = {
        layout = "scrolling", gaps_in = 5, gaps_out = 10, border_size = 2,
    },
    scrolling = {
        fullscreen_on_one_column = false, column_width = 1.0,
        explicit_column_widths = "0.5, 0.66667, 1.0", follow_focus = 1,
        follow_min_visible = 1.0, wrap_focus = false, wrap_swapcol = false,
    },
    decoration = {
        rounding = 18,
        shadow = { enabled = true, range = 16, render_power = 3, offset = { 0, 3 } },
        blur = { enabled = true, size = 5, passes = 3, noise = 0 },
    },
    input = {
        kb_layout = "us_qwerty-fr", kb_variant = "qwerty-fr",
        repeat_delay = 400, repeat_rate = 25, numlock_by_default = true, follow_mouse = 1,
        touchpad = { tap_to_click = true, tap_and_drag = true, drag_lock = true, natural_scroll = true, disable_while_typing = true },
    },
    cursor = { hide_on_key_press = true, inactive_timeout = 3 },
    binds = { workspace_back_and_forth = true },
    misc = { disable_hyprland_logo = true, force_default_wallpaper = 0 },
})

local configHome = os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config"
dofile(configHome .. "/hypr/prism-colors.lua")

hl.animation({ leaf = "global", enabled = true, speed = 1.6, bezier = "default" })
hl.animation({ leaf = "windows", enabled = true, speed = 1.5, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.8, bezier = "default" })
hl.animation({ leaf = "layers", enabled = true, speed = 1.2, bezier = "default" })

-- Flou des cartes Prism (pas du voile plein écran ni des couches bureau/fond d'écran).
hl.layer_rule({
    match = { namespace = "^(prism-modal|prism-notification|prism-osd)$" },
    blur = true,
    ignore_alpha = 0.01,
})

hl.window_rule({ name = "keep-gaps", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({
    name = "float-controls",
    match = { class = [[(\.blueman-manager-wrapped|org\.pulseaudio\.pavucontrol|xdg-desktop-portal-(gtk|gnome))]] },
    float = true,
})
hl.window_rule({
    name = "picture-in-picture", match = { class = "(zen.*|.*firefox)", title = "Picture-in-Picture" },
    float = true, size = "480 270", move = "monitor_w-window_w-32 32",
})
hl.window_rule({
    name = "steam-toast", match = { class = "steam", title = [[notificationtoasts_\d+_desktop]] },
    float = true, no_initial_focus = true, move = "monitor_w-window_w-10 monitor_h-window_h-10",
})

local function bind(keys, action, options)
    hl.bind("SUPER + " .. keys, action, options)
end
local function run(keys, command, options)
    bind(keys, dsp.exec_cmd(command), options)
end

run("T", "kitty")
run("Return", "kitty")
run("E", "kitty -e yazi")
run("Space", prism .. "launcher toggle")
run("A", prism .. "search toggle")
run("SHIFT + Space", prism .. "search toggle")
run("V", prism .. "clipboard toggle")
run("Y", prism .. "wallpaper toggle")
run("CTRL + N", prism .. "notif toggle")
run("X", prism .. "power toggle")
bind("Escape", function()
    for _, card in ipairs({ "launcher", "search", "clipboard", "wallpaper", "notif", "power", "emoji", "settings", "keybinds" }) do
        hl.exec_cmd(prism .. card .. " close")
    end
end, { dont_inhibit = true })
run("ALT + L", prism .. "lock lock", { dont_inhibit = true })
run("O", prism .. "switcher show")
run("Tab", prism .. "switcher show")
run("ALT + E", prism .. "emoji toggle")
run("ALT + C", prism .. "colorpicker toggle")
run("ALT + comma", prism .. "settings toggle")
run("ALT + slash", prism .. "keybinds toggle")
run("SHIFT + R", prism .. "screenshot record")
hl.bind("SHIFT + Print", dsp.exec_cmd(prism .. "screenshot screen"))
run("SHIFT + B", "hyprshade-work toggle blue-light-filter")
bind("SHIFT + E", dsp.exit())
bind("Q", dsp.window.close())
hl.bind("ALT + F4", dsp.window.close())
bind("F", dsp.window.fullscreen({ mode = "maximized" }))
bind("SHIFT + F", dsp.window.fullscreen())
bind("SHIFT + T", dsp.window.float({ action = "toggle" }))
bind("SHIFT + V", function()
    local window = hl.get_active_window()
    if window then
        hl.dispatch(dsp.window.cycle_next({ tiled = window.floating, floating = not window.floating }))
    end
end)
bind("W", dsp.group.toggle())
bind("CTRL + O", dsp.focus({ monitor = "+1" }))
bind("SHIFT + O", dsp.window.move({ monitor = "+1", follow = true }))
run("CTRL + P", [[sleep 0.2; hyprctl dispatch 'hl.dsp.dpms({ action = "off" })']])
hl.bind("ALT + Tab", dsp.window.cycle_next())
hl.bind("ALT + SHIFT + Tab", dsp.window.cycle_next({ next = false }))

for _, direction in ipairs({
    { "Left", "H", "l", "left" }, { "Right", "L", "r", "right" },
    { "Down", "J", "d", "down" }, { "Up", "K", "u", "up" },
}) do
    local arrow, vim, short, name = table.unpack(direction)
    for _, key in ipairs({ arrow, vim }) do
        bind(key, dsp.focus({ direction = name }))
        bind("SHIFT + " .. key, (short == "l" or short == "r")
            and dsp.layout("swapcol " .. short) or dsp.window.swap({ direction = name }))
        if key == vim or short == "l" or short == "r" then
            bind("CTRL + " .. key, dsp.focus({ monitor = short }))
        end
        bind("CTRL + SHIFT + " .. key, dsp.window.move({ monitor = short, follow = true }))
    end
end

-- Les touches 1 à 9 désignent les bureaux de l'écran actif.
local function localWorkspace(monitor, slot, relative)
    local current = monitor.active_workspace and monitor.active_workspace.id or 1
    local offset = workspaceOffsets[monitor.name]
        or math.floor((math.max(current, 1) - 1) / workspacesPerMonitor) * workspacesPerMonitor
    if relative then
        return math.max(offset + 1, math.min(offset + workspacesPerMonitor, current + slot))
    end
    return offset + slot
end

local function workspaceAction(slot, move, relative)
    return function()
        local monitor = hl.get_active_monitor()
        if not monitor then return end

        local target = localWorkspace(monitor, slot, relative)
        if relative and monitor.active_workspace and target == monitor.active_workspace.id then return end
        if move then
            hl.dispatch(dsp.window.move({ workspace = target }))
        else
            hl.dispatch(dsp.focus({ workspace = target }))
        end
    end
end

for slot = 1, workspacesPerMonitor do
    bind(tostring(slot), workspaceAction(slot, false))
    bind("SHIFT + " .. slot, workspaceAction(slot, true))
end
for _, direction in ipairs({
    { "Page_Down", "U", "Down", "mouse_down", 1, "r" },
    { "Page_Up", "I", "Up", "mouse_up", -1, "l" },
}) do
    local page, letter, arrow, wheel, step, horizontal = table.unpack(direction)
    for _, key in ipairs({ page, letter, wheel }) do
        bind(key, workspaceAction(step, false, true))
    end
    for _, key in ipairs({ arrow, letter, wheel }) do
        bind("CTRL + " .. key, workspaceAction(step, true, true))
    end
    bind("SHIFT + " .. wheel, dsp.layout("focus " .. horizontal))
    bind("CTRL + SHIFT + " .. wheel, dsp.layout("swapcol " .. horizontal))
end

bind("bracketleft", dsp.layout("consume_or_expel prev"))
bind("bracketright", dsp.layout("consume_or_expel next"))
bind("period", dsp.layout("expel"))
bind("mouse_right", dsp.layout("focus r"))
bind("mouse_left", dsp.layout("focus l"))
bind("CTRL + mouse_right", dsp.layout("swapcol r"))
bind("CTRL + mouse_left", dsp.layout("swapcol l"))
bind("R", dsp.layout("colresize +conf"))
bind("CTRL + F", dsp.layout("colresize 1.0"))
bind("C", dsp.layout("center"))
bind("CTRL + C", dsp.layout("fit_into_view"))
bind("minus", dsp.layout("colresize -0.1"))
bind("equal", dsp.layout("colresize +0.1"))
bind("SHIFT + minus", dsp.window.resize({ x = 0, y = -50, relative = true }))
bind("SHIFT + equal", dsp.window.resize({ x = 0, y = 50, relative = true }))
bind("mouse:272", dsp.window.drag(), { mouse = true })
bind("mouse:273", dsp.window.resize(), { mouse = true })

local screenshot = [[dir="$HOME/Pictures/Screenshots"; mkdir -p "$dir" && ]]
local filename = [["$dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"]]
local region = screenshot .. [[region=$(slurp) && grim -g "$region" ]] .. filename
hl.bind("Print", dsp.exec_cmd(prism .. "screenshot toggle"))
run("P", region)
run("SHIFT + P", screenshot .. [[region=$(hyprctl activewindow -j | jq -er 'select(.at and .size) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"') && grim -g "$region" ]] .. filename)

for key, action in pairs({
    XF86AudioRaiseVolume = prism .. "osd volume +3%",
    XF86AudioLowerVolume = prism .. "osd volume -3%",
    XF86AudioMute = prism .. "osd volume mute",
    XF86AudioMicMute = "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle",
    XF86MonBrightnessUp = prism .. "osd brightness +5%",
    XF86MonBrightnessDown = prism .. "osd brightness -5%",
    XF86AudioNext = "playerctl next",
    XF86AudioPrev = "playerctl previous",
    XF86AudioPlay = "playerctl play-pause",
    XF86AudioPause = "playerctl play-pause",
}) do
    hl.bind(key, dsp.exec_cmd(action), { locked = true, repeating = key:match("Volume$") ~= nil or key:match("Brightness") ~= nil })
end

if not nested then
    hl.on("config.reloaded", function()
        hl.exec_cmd("hyprshade-work auto")
    end)
end

hl.on("hyprland.start", function()
    if nested then
        hl.exec_cmd("prismd")
        return
    end
    hl.exec_cmd("zen-beta", { workspace = "1 silent" })
    hl.exec_cmd("hyprshade-work auto")
    hl.dispatch(dsp.focus({ monitor = "DP-3" }))
end)
