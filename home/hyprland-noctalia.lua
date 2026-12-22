-- Session Hyprland (home et work) avec le shell Verre (home/verre.nix).
-- Raccourcis du shell : hl.dsp.global("verre:<nom>"), noms dans home/verre/shell.qml (actions).
local nested = os.getenv("WORK_HYPRLAND_NESTED") == "1"
local dsp = hl.dsp
local function verre(name) return dsp.global("verre:" .. name) end
-- Bureaux fixes par écran : Super+1..5 -> écran principal, Super+6..9 et 0 -> BenQ.
-- Super+N va toujours au même bureau, quel que soit l'écran actif.
local workspaceRanges = {
    ["DP-2"] = { 1, 5 },      -- Samsung C27JG5x (home), principal
    ["HDMI-A-3"] = { 1, 5 },  -- 2e écran (work), principal
    ["DP-3"] = { 6, 10 },     -- BenQ GL2460, à gauche
    ["HDMI-A-1"] = { 11, 15 }, -- TV
}

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
if not nested then
    -- Écrans des deux machines (un écran absent est ignoré). Un ~/.config/hypr/hyprmon.lua
    -- écrit par HyprMon passe par-dessus (chargé plus bas).
    local hostFile = io.open("/etc/hostname", "r")
    local host = hostFile and hostFile:read("l") or ""
    if hostFile then hostFile:close() end
    -- BenQ GL2460, à gauche ; sur home, centré verticalement à côté du Samsung 1440p.
    hl.monitor({ output = "DP-3", mode = "1920x1080@60", position = host == "home" and "0x540" or "0x0", scale = 1 })
    hl.monitor({ output = "DP-2", mode = "2560x1440@143.998", position = "1920x360", scale = 1 })  -- Samsung C27JG5x (home)
    hl.monitor({ output = "HDMI-A-3", mode = "1920x1080@60", position = "1920x0", scale = 1 })     -- 2e écran (work)
    for monitor, range in pairs(workspaceRanges) do
        for id = range[1], range[2] do
            hl.workspace_rule({ workspace = tostring(id), monitor = monitor, default = id == range[1] })
        end
    end
end
hl.env("XCURSOR_THEME", "capitaine-cursors")
hl.env("XCURSOR_SIZE", "24")

hl.config({
    general = {
        layout = "dwindle", gaps_in = 5, gaps_out = 10, border_size = 2,
    },
    dwindle = { preserve_split = true },
    decoration = {
        rounding = 20, rounding_power = 2,
        -- Discrete : courte et transparente (défaut Hyprland ee1a1a1a, quasi opaque).
        shadow = { enabled = true, range = 8, render_power = 3, offset = { 0, 2 }, color = "rgba(00000055)" },
        -- Fenêtres opaques, sauf kitty (règle "kitty-translucent") ; menus et popups
        -- floutés. Sans xray, une fenêtre floute ce qui est vraiment derrière.
        active_opacity = 1.0, inactive_opacity = 1.0, fullscreen_opacity = 1.0,
        blur = {
            enabled = true, xray = false, size = 6, passes = 3, vibrancy = 0.1696,
            new_optimizations = true, popups = true, popups_ignorealpha = 0.2,
        },
    },
    input = {
        kb_layout = "us_qwerty-fr", kb_variant = "qwerty-fr",
        repeat_delay = 400, repeat_rate = 25, numlock_by_default = true, follow_mouse = 1,
        touchpad = { tap_to_click = true, tap_and_drag = true, drag_lock = true, natural_scroll = true, disable_while_typing = true },
    },
    cursor = { hide_on_key_press = true, inactive_timeout = 3 },
    binds = { workspace_back_and_forth = true },
    misc = { disable_hyprland_logo = true, force_default_wallpaper = 0, allow_session_lock_restore = true },
})

local configHome = os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config"
if not nested then
    local hyprmon = configHome .. "/hypr/hyprmon.lua"
    local file = io.open(hyprmon, "r")
    if file then
        file:close()
        dofile(hyprmon)
    end
end

-- Couleurs des bordures : l'accent du shell, tiré du fond d'écran (écrit par Verre, Theme.qml).
local verreColors = configHome .. "/hypr/verre.lua"
local colorsFile = io.open(verreColors, "r")
if colorsFile then
    colorsFile:close()
    local ok, theme = pcall(dofile, verreColors)
    if ok and type(theme) == "table" and theme.apply_theme then theme.apply_theme() end
end

hl.animation({ leaf = "global", enabled = true, speed = 1.6, bezier = "default" })
hl.animation({ leaf = "windows", enabled = true, speed = 1.5, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.8, bezier = "default" })
hl.animation({ leaf = "layers", enabled = true, speed = 1.2, bezier = "default" })

-- Les autres surfaces (menus d'autres applis, notifications, sélecteurs…) floutées aussi.
hl.layer_rule({ name = "blur-all-layers", match = { namespace = ".*" }, blur = true, ignore_alpha = 0.3 })
-- Verre anime ses propres surfaces et les peint en noir opaque : ni animation Hyprland par-dessus,
-- ni flou (sur des calques plein écran, le flou se calculait pour rien à chaque image).
hl.layer_rule({ name = "verre-layers", match = { namespace = "^verre.*" }, no_anim = true, blur = false })
-- Pas de flou sous la pipette.
hl.layer_rule({ name = "no-blur-selection", match = { namespace = "^(selection|hyprpicker)$" }, blur = false })

-- Seul kitty reste translucide (actif 0.9, inactif 0.82).
hl.window_rule({ name = "kitty-translucent", match = { class = "kitty" }, opacity = "0.9 0.82" })

-- Restent opaques : vidéos, jeux, images.
hl.window_rule({ name = "opaque-media", match = { content = "video" }, opaque = true })
hl.window_rule({ name = "opaque-games", match = { content = "game" }, opaque = true })
hl.window_rule({
    name = "opaque-apps",
    match = { class = [[(mpv|vlc|steam_app_.*|gamescope|.*\.exe|org\.gnome\.Loupe|imv|com\.obsproject\.Studio)]] },
    opaque = true,
})

hl.window_rule({ name = "keep-gaps", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({
    name = "float-controls",
    match = { class = [[(\.blueman-manager-wrapped|org\.pulseaudio\.pavucontrol|xdg-desktop-portal-(gtk|gnome))]] },
    float = true,
})
-- Explorateur de Verre ouvert par une autre appli (choisir un fichier) : au milieu, par-dessus.
hl.window_rule({
    name = "verre-choose", match = { class = "verre-files", title = ".* — Choose$" },
    float = true, center = true, size = "1040 700",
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
run("E", "files")
run("CTRL + E", "kitty -e yazi")
bind("Space", verre("launcher"))
bind("A", verre("launcher"))
bind("V", verre("clipboard"))
bind("Tab", verre("overview"))
bind("M", verre("mode"))
-- La fenêtre active fond dans le cadre ; Maj fait revenir la dernière.
bind("D", verre("sink"))
bind("SHIFT + D", verre("surface"))
bind("Z", verre("rewind"))
bind("slash", verre("guide"))
-- Alt+Tab : tape rapide = fenêtre précédente ; Alt maintenu = choisir. Relâcher Alt valide,
-- sans priver l'application de la touche.
hl.bind("ALT + Tab", verre("switchNext"))
hl.bind("ALT + SHIFT + Tab", verre("switchPrev"))
hl.bind("ALT + Alt_L", verre("switchEnd"), { release = true, transparent = true, non_consuming = true })
bind("G", verre("games")) -- en jeu : menu par-dessus la partie
bind("SHIFT + G", verre("agents"))
bind("Y", verre("walls"))
bind("S", verre("settings"))
bind("comma", verre("settings"))
bind("CTRL + N", verre("notifs"))
bind("N", verre("dnd"))
bind("X", verre("power"))
bind("ALT + L", verre("lock"), { dont_inhibit = true })
run("SHIFT + C", "hyprpicker -a")
bind("SHIFT + B", verre("night"))
-- Helium reste ouvert dans un workspace caché : Super+B l'affiche en une image, sans relancer le navigateur.
bind("B", dsp.workspace.toggle_special("browser"))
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

for _, direction in ipairs({
    { "Left", "H", "l", "left" }, { "Right", "L", "r", "right" },
    { "Down", "J", "d", "down" }, { "Up", "K", "u", "up" },
}) do
    local arrow, vim, short, name = table.unpack(direction)
    for _, key in ipairs({ arrow, vim }) do
        bind(key, dsp.focus({ direction = name }))
        bind("SHIFT + " .. key, dsp.window.swap({ direction = name }))
        if key == vim or short == "l" or short == "r" then
            bind("CTRL + " .. key, dsp.focus({ monitor = short }))
        end
        bind("CTRL + SHIFT + " .. key, dsp.window.move({ monitor = short, follow = true }))
    end
end

-- Super+1..9, 0 : bureau 1..10 (sur son écran) ; avec Maj : y envoyer la fenêtre.
for id = 1, 10 do
    local key = tostring(id % 10)
    bind(key, dsp.focus({ workspace = id }))
    bind("SHIFT + " .. key, dsp.window.move({ workspace = id }))
end

-- Bureau précédent / suivant sans quitter la plage de l'écran actif.
local function workspaceAction(step, move)
    return function()
        local monitor = hl.get_active_monitor()
        if not monitor or not monitor.active_workspace then return end
        local current = monitor.active_workspace.id
        local range = workspaceRanges[monitor.name] or { current, current }
        local target = math.max(range[1], math.min(range[2], current + step))
        if target == current then return end
        if move then
            hl.dispatch(dsp.window.move({ workspace = target }))
        else
            hl.dispatch(dsp.focus({ workspace = target }))
        end
    end
end
for _, direction in ipairs({
    { "Page_Down", "U", "Down", "mouse_down", 1 },
    { "Page_Up", "I", "Up", "mouse_up", -1 },
}) do
    local page, letter, arrow, wheel, step = table.unpack(direction)
    for _, key in ipairs({ page, letter, wheel }) do
        bind(key, workspaceAction(step, false))
    end
    for _, key in ipairs({ arrow, letter, wheel }) do
        bind("CTRL + " .. key, workspaceAction(step, true))
    end
end

bind("R", dsp.layout("togglesplit"))
bind("minus", dsp.window.resize({ x = -50, y = 0, relative = true }))
bind("equal", dsp.window.resize({ x = 50, y = 0, relative = true }))
bind("SHIFT + minus", dsp.window.resize({ x = 0, y = -50, relative = true }))
bind("SHIFT + equal", dsp.window.resize({ x = 0, y = 50, relative = true }))
bind("mouse:272", dsp.window.drag(), { mouse = true })
bind("mouse:272", verre("grab"), { non_consuming = true }) -- secouer une fenêtre fait des vagues
bind("mouse:273", dsp.window.resize(), { mouse = true })

-- Captures Verre : écran figé, survol + clic = fenêtre, glisser = zone, presse-papiers seul ;
-- Maj ajoute flèches, cadres et crayon avant la copie ; Ctrl+Maj = écran entier dans un fichier.
hl.bind("Print", verre("shot"))
bind("P", verre("shot"))
bind("SHIFT + P", verre("draw"))
bind("CTRL + SHIFT + P", verre("screen"))

-- Volume et lecture via Verre (jauge sous l'horloge) ; luminosité directe (écrans à rétroéclairage seulement).
for key, action in pairs({
    XF86AudioRaiseVolume = verre("volumeUp"),
    XF86AudioLowerVolume = verre("volumeDown"),
    XF86AudioMute = verre("mute"),
    XF86AudioMicMute = verre("micMute"),
    XF86AudioNext = verre("next"),
    XF86AudioPrev = verre("prev"),
    XF86AudioPlay = verre("play"),
    XF86AudioPause = verre("play"),
    XF86MonBrightnessUp = dsp.exec_cmd("brightnessctl set 5%+"),
    XF86MonBrightnessDown = dsp.exec_cmd("brightnessctl set 5%-"),
}) do
    hl.bind(key, action, { locked = true, repeating = key:match("Volume$") ~= nil or key:match("Brightness") ~= nil })
end

hl.on("hyprland.start", function()
    hl.exec_cmd("sh ~/.config/quickshell/verre/control/keep.sh") -- le relance s'il meurt : il tient le verrou
    if nested then return end
    hl.exec_cmd("zen-beta", { workspace = "1 silent" })
    hl.exec_cmd("helium", { workspace = "special:browser silent" })
    hl.exec_cmd("hyprshade-work on vibrance")
    hl.dispatch(dsp.focus({ workspace = 1 }))
end)

-- Un rechargement de la config efface le shader d'écran : on le remet (modules/hyprland-work.nix).
if not nested then
    hl.on("config.reloaded", function()
        hl.exec_cmd("hyprshade-work on vibrance")
    end)
end
