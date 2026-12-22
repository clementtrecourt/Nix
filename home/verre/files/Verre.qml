pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The shell's look for a process of its own: same settings file, read and never written, and the
// same colour out of the same wallpaper (../Verre.qml).
Singleton {
    id: s
    readonly property alias cfg: adapter
    FileView {
        path: Quickshell.env("HOME") + "/.config/verre/settings.json"
        watchChanges: true; blockLoading: true; printErrors: false
        onFileChanged: reload()
        JsonAdapter {
            id: adapter
            property real size: 1
            property real accentLightness: .76
            property real speed: 1
            property string face: "Google Sans Flex"
            property string wallpaper: ""
            property string wallpaperThumb: ""
            property real gleam: .5
        }
    }
    ColorQuantizer {
        id: swatches
        readonly property string path: adapter.wallpaperThumb || adapter.wallpaper
        source: path ? "file://" + path : ""
        depth: 4; rescaleSize: 160
    }
    readonly property color seed: Array.from(swatches.colors).reduce((a, b) => b.hslSaturation * b.hslLightness > a.hslSaturation * a.hslLightness ? b : a, Qt.color("#888888"))
    property color accent: Qt.hsla(seed.hslHue, Math.min(1, seed.hslSaturation * 2.4), adapter.accentLightness, 1)
    Behavior on accent { ColorAnimation { duration: s.ms(420) } }
    readonly property color surface: "#000000"
    readonly property color raised: "#0e0e0e"
    readonly property color ink: "#fffaf2"
    readonly property color mute: "#8c8781"
    readonly property string face: adapter.face
    readonly property string icons: "Material Symbols Rounded"
    readonly property var spatial: [0.38, 1.21, 0.22, 1, 1, 1]
    readonly property var accel: [0.3, 0, 0.8, 0.15, 1, 1]
    readonly property real fillet: 22
    readonly property real frame: 10
    property bool dragging: false
    function scaleFor(height) { return 1 }
    function ms(n) { return Math.round(n / Math.max(.25, adapter.speed)) }
    SystemClock { id: minutes; precision: SystemClock.Minutes }
    readonly property vector2d sun: {
        const h = minutes.hours + minutes.minutes / 60, a = Math.PI * (h - 6) / 12
        const day = h > 6.5 && h < 19.5, x = day ? -Math.cos(a) : -.55, y = day ? -Math.max(.45, Math.sin(a)) : -.85
        const n = Math.hypot(x, y)
        return Qt.vector2d(x / n, y / n)
    }
    // Its own scope: what is opened from here outlives the window.
    function launch(command, where) {
        Quickshell.execDetached({ command: ["systemd-run", "--user", "--scope", "--collect", "--quiet", "--slice=app.slice", ...command], workingDirectory: where || Quickshell.env("HOME") })
    }
}
