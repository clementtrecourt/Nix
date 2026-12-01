-- Bordures Hyprland aux couleurs de Prism (~/.config/prism/colors.json, écrit par
-- matugen à chaque changement de fond d'écran). Rechargé par hyprland-prism-colors.path.
local configHome = os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config"
local palette = {}
local file = io.open(configHome .. "/prism/colors.json", "r")
if file then
    local text = file:read("*a")
    file:close()
    for name, hex in text:gmatch('"([%w_]+)"%s*:%s*"#?(%x%x%x%x%x%x)"') do
        palette[name] = hex
    end
end

local function color(name, fallback, alpha)
    return "rgba(" .. (palette[name] or fallback) .. alpha .. ")"
end

local active = color("primary", "e6e6e6", "ff")
local inactive = color("outline_variant", "1f1f23", "b3")
local locked = color("secondary", "d1b8ef", "ff")

hl.config({
    general = {
        col = { active_border = active, inactive_border = inactive },
    },
    group = {
        col = {
            border_active = active, border_inactive = inactive,
            border_locked_active = locked, border_locked_inactive = inactive,
        },
        groupbar = {
            col = { active = active, inactive = inactive, locked_active = locked, locked_inactive = inactive },
            text_color = color("on_primary", "141417", "ff"),
            text_color_inactive = color("on_surface", "e6e6e6", "ff"),
            text_color_locked_active = color("on_primary", "141417", "ff"),
            text_color_locked_inactive = color("on_surface", "e6e6e6", "ff"),
        },
    },
    decoration = {
        shadow = { color = color("shadow", "000000", "38") },
    },
})
