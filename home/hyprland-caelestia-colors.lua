local configHome = os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config"
local loaded, palette = pcall(dofile, configHome .. "/hypr/scheme/current.lua")
if not loaded or type(palette) ~= "table" then palette = {} end

local function color(name, fallback, alpha)
    local hex = palette[name]
    if type(hex) ~= "string" or not hex:match("^%x%x%x%x%x%x$") then hex = fallback end
    return "rgba(" .. hex .. alpha .. ")"
end

local active = color("primary", "e6e6e6", "ff")
local inactive = color("outlineVariant", "1f1f23", "b3")
local locked = color("tertiary", "d1b8ef", "ff")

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
            text_color = color("onPrimary", "141417", "ff"),
            text_color_inactive = color("onSurface", "e6e6e6", "ff"),
            text_color_locked_active = color("onTertiary", "141417", "ff"),
            text_color_locked_inactive = color("onSurface", "e6e6e6", "ff"),
        },
    },
    decoration = {
        shadow = { color = color("shadow", "000000", "38") },
    },
})
