import QtQuick
import Quickshell
import Quickshell.Io

// Hands the shell colours to Hyprland window borders and kitty, so windows match the frame.
// Follows the wallpaper preview too, a quarter second after the colour settles.
Scope {
    id: t
    readonly property color accent: Verre.accentTarget
    // Browsing the games recolours the shell only: rewriting every terminal at each step would not do.
    onAccentChanged: if (Verre.stage !== "games" && !Verre.playing) settle.restart()
    Component.onCompleted: settle.restart()
    Timer { id: settle; interval: 250; onTriggered: t.write() }

    function hex(c) { return c.toString().slice(-6) }
    // Terminal colours keep their meaning (red stays red) but lean towards the accent and share
    // its saturation, so they sit with the wallpaper; blue is the accent itself.
    function tone(hue, light) {
        const a = accent.hslHue * 360
        const d = ((a - hue + 540) % 360) - 180
        const s = Math.max(.35, Math.min(.7, accent.hslSaturation * .9))
        return hex(Qt.hsla(((hue + d * .18 + 360) % 360) / 360, s, light, 1))
    }

    readonly property string hyprLua: {
        const a = "rgb(" + hex(accent) + ")", off = "rgb(000000)"
        return "hl.config({ general = { col = { active_border = \"" + a + "\", inactive_border = \"" + off + "\" } }, "
            + "group = { col = { border_active = \"" + a + "\", border_inactive = \"" + off + "\", border_locked_active = \"" + a + "\", border_locked_inactive = \"" + off + "\" }, "
            + "groupbar = { col = { active = \"" + a + "\", inactive = \"" + off + "\", locked_active = \"" + a + "\", locked_inactive = \"" + off + "\" } } } })"
    }
    readonly property string kitty: {
        const a = hex(accent), ink = hex(Verre.ink), mute = hex(Verre.mute)
        const light = hex(Qt.hsla(accent.hslHue, accent.hslSaturation, Math.min(.9, accent.hslLightness + .08), 1))
        const hues = [0, 120, 45, -1, 300, 185]
        const lines = [
            "# Written by Verre from the wallpaper accent.",
            "foreground #" + ink, "background #000000",
            "selection_foreground #000000", "selection_background #" + a,
            "cursor #" + a, "cursor_text_color #000000", "url_color #" + a,
            "active_border_color #" + a, "inactive_border_color #1a1a1a", "bell_border_color #" + tone(0, .66),
            "active_tab_foreground #000000", "active_tab_background #" + a,
            "inactive_tab_foreground #" + mute, "inactive_tab_background #0e0e0e", "tab_bar_background #000000",
            "color0 #000000", "color8 #" + hex(Qt.hsla(accent.hslHue, .06, .32, 1)),
            "color7 #" + hex(Qt.hsla(accent.hslHue, .08, .82, 1)), "color15 #" + ink
        ]
        hues.forEach((h, i) => {
            lines.push("color" + (i + 1) + " #" + (h < 0 ? a : tone(h, .68)))
            lines.push("color" + (i + 9) + " #" + (h < 0 ? light : tone(h, .78)))
        })
        return lines.join("\n") + "\n"
    }

    // Startup copies: hyprland-noctalia.lua loads hypr/verre.lua, kitty.conf includes themes/verre.conf.
    FileView { id: hyprFile; path: Verre.home + "/.config/hypr/verre.lua" }
    FileView { id: kittyFile; path: Verre.home + "/.config/kitty/themes/verre.conf" }
    function write() {
        hyprFile.setText("-- Written by Verre: window borders in the shell colours.\nreturn { apply_theme = function() " + hyprLua + " end }\n")
        kittyFile.setText(kitty)
        // Live copies: Hyprland takes the Lua directly; kitty rereads its config on SIGUSR1, once
        // the file is on disk (the write is asynchronous).
        Quickshell.execDetached(["hyprctl", "eval", hyprLua])
        reload.restart()
        later.restart()
    }
    // What the login screen shows next time (nix/greeter.nix); nothing where it is not installed.
    function greet() {
        if (!Verre.cfg.wallpaper || Verre.previewThumb) return
        Quickshell.execDetached(["python3", Verre.control, "greeter", Verre.cfg.wallpaper, JSON.stringify({ accent: String(accent), face: Verre.cfg.face, speed: Verre.cfg.speed })])
    }
    Timer { id: later; interval: 4000; onTriggered: t.greet() }
    Connections { target: Verre.cfg; function onWallpaperChanged() { later.restart() } function onFaceChanged() { later.restart() } }
    Timer { id: reload; interval: 300; onTriggered: Quickshell.execDetached(["pkill", "-USR1", "-x", ".kitty-wrapped"]) }
}
