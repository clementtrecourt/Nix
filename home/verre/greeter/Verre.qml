pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Stand-in for the shell's own singleton: what the lock face needs, read from the few settings
// the session leaves for the login screen (Theme.qml).
Singleton {
    id: s
    readonly property string look: Quickshell.env("VERRE_LOOK") || "/var/lib/verre-greeter"
    FileView {
        path: s.look + "/look.json"; blockLoading: true; printErrors: false
        JsonAdapter { id: data; property string accent: "#c8b8e8"; property string face: "Rubik"; property real speed: 1 }
    }
    // The font's own file: the login user sees none of the fonts installed for the owner.
    FontLoader { id: own; source: "file://" + s.look + "/face.font" }
    readonly property QtObject cfg: QtObject {
        readonly property string wallpaper: s.look + "/wall.jpg"
        readonly property string wallpaperThumb: ""
        readonly property int edge: 0
        readonly property int radius: 0
    }
    readonly property color accent: data.accent
    readonly property color surface: "#000000"
    readonly property color raised: "#0e0e0e"
    readonly property color ink: "#fffaf2"
    readonly property color mute: "#8c8781"
    readonly property string face: own.status === FontLoader.Ready ? own.name : data.face
    readonly property string icons: "Material Symbols Rounded"
    readonly property var spatial: [0.38, 1.21, 0.22, 1, 1, 1]
    function ms(n) { return Math.round(n / Math.max(.25, data.speed)) }
    readonly property vector2d sun: Qt.vector2d(-.543, -.840)
    readonly property int unread: 0
    readonly property bool timing: false
    readonly property real timerLeft: 0
}
