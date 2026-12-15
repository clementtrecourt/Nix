pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Notifications

// Shared state: settings on disk, wallpaper colours, the open panel, motion curves.
Singleton {
    id: s
    readonly property string home: Quickshell.env("HOME")
    readonly property string control: Quickshell.shellDir + "/control/verre.py"
    readonly property alias cfg: adapter
    // The screen that carries the frame, the drawers and the wallpaper preview: the main
    // screen of home (DP-2) or work (HDMI-A-3), else the first one (nested sessions).
    readonly property var screen: ["DP-2", "HDMI-A-3"].map(n => Quickshell.screens.find(s => s.name === n)).find(s => s) ?? Quickshell.screens[0]

    // The one UI state: "" (rest), a corner being hovered, or an open drawer.
    property string stage: ""
    readonly property var drawers: ["launcher", "clipboard", "walls", "power", "capture", "settings", "notifs"]
    readonly property bool modal: drawers.includes(stage)
    // Every screen has a frame; a drawer opens on one: where it was called from (a corner),
    // else the focused monitor (keys, IPC).
    property string stageScreen: ""
    readonly property string focusName: Hyprland.focusedMonitor?.name ?? screen?.name ?? ""
    function open(name, where) { stageScreen = where || focusName; stage = name }
    function toggle(name) { if (stage === name) stage = ""; else open(name) }
    signal lockNow()
    SystemClock { id: minutes; precision: SystemClock.Minutes }
    function nightHours(h) {
        const a = adapter.nightFrom, b = adapter.nightTo
        return a > b ? h >= a || h < b : h >= a && h < b
    }
    readonly property bool night: adapter.nightMode === "on" || (adapter.nightMode === "auto" && nightHours(minutes.hours))
    function toggleNight() {
        adapter.nightMode = adapter.nightMode !== "auto" ? "auto" : night ? "off" : "on"
        say(adapter.nightMode === "auto" ? "Filtre automatique" : adapter.nightMode === "on" ? "Filtre de lumière bleue" : "Filtre coupé")
    }
    signal shootNow()
    signal captureNow(string key)
    property bool recording: false
    property string notice: ""

    FileView {
        id: settingsFile
        path: s.home + "/.config/verre/settings.json"
        watchChanges: true
        // Skip the echo of our own write: reloading mid-drag snaps a slider back.
        onFileChanged: if (!saving.running) reload()
        // A slider drag changes values every frame; write once it settles.
        onAdapterUpdated: saving.restart()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter() }
        JsonAdapter {
            id: adapter
            property int edge: 9
            property int radius: 34
            property int inset: 7
            property real accentLightness: .76
            property real speed: 1
            property string face: "Google Sans Flex"
            property string wallpaper: s.home + "/Pictures/Wallpapers/1222.png"
            // 400x225 thumbnail of the wallpaper: colours come from it (~3 ms to decode
            // against 0.2-0.45 s for a large original), so a preview recolours at once.
            property string wallpaperThumb: ""
            property var launches: ({})
            property bool dnd: false
            // Blue-light filter: "auto" follows the hours below, "on"/"off" force it.
            property string nightMode: "auto"
            property int nightFrom: 18
            property int nightTo: 7
            property int nightTemp: 3000
        }
    }

    Timer { id: saving; interval: 400; onTriggered: settingsFile.writeAdapter() }
    function saveNow() { saving.stop(); settingsFile.writeAdapter() }

    // Wallpaper picker preview, read by the backdrop process; "" = show the saved wallpaper.
    FileView { id: previewFile; path: Quickshell.env("XDG_RUNTIME_DIR") + "/verre-wallpaper-preview" }
    // Never empty: an empty write does not create the file and the backdrop would warn.
    // item = a picker entry ({path, screen, thumb}) or null to go back to the saved wallpaper;
    // where = name of the screen showing the picker.
    property string previewThumb: ""
    function preview(item, where) {
        previewFile.setText((item ? item.path + "\t" + item.screen + "\t" + where : "") + "\n")
        previewThumb = item ? item.thumb : ""
    }
    Component.onCompleted: preview(null)

    ColorQuantizer {
        id: swatches
        // The previewed picture recolours the shell as if it were applied.
        source: "file://" + (s.previewThumb || adapter.wallpaperThumb || adapter.wallpaper)
        depth: 4
        rescaleSize: 160
    }
    // Most colourful and bright swatch: dark wallpapers give near-black swatches otherwise.
    readonly property color seed: Array.from(swatches.colors).reduce((a, b) =>
        b.hslSaturation * b.hslLightness > a.hslSaturation * a.hslLightness ? b : a, Qt.color("#888888"))
    // accentTarget is the colour itself; accent fades to it for the shell's own drawing.
    readonly property color accentTarget: Qt.hsla(seed.hslHue, Math.min(1, seed.hslSaturation * 2.4), adapter.accentLightness, 1)
    property color accent: accentTarget
    Behavior on accent { ColorAnimation { duration: s.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: s.emphasized } }
    readonly property color surface: "#000000"
    readonly property color raised: "#0e0e0e"
    readonly property color ink: "#fffaf2"
    readonly property color mute: "#8c8781"
    readonly property string face: adapter.face
    readonly property string icons: "Material Symbols Rounded"

    // Material 3 expressive curves, as Caelestia uses them.
    readonly property var spatial: [0.38, 1.21, 0.22, 1, 1, 1]
    readonly property var emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
    readonly property var accel: [0.3, 0, 0.8, 0.15, 1, 1]
    // Settles without overshoot: for motion repeated under the user's fingers (typing).
    readonly property var decel: [0.05, 0.7, 0.1, 1, 1, 1]
    function ms(n) { return Math.round(n / Math.max(.25, adapter.speed)) }

    // Apps get their own scope: restarting the shell must not kill what it launched.
    function launch(command, workdir) {
        Quickshell.execDetached({
            command: ["systemd-run", "--user", "--scope", "--collect", "--quiet", "--slice=app.slice", ...command],
            workingDirectory: workdir || s.home
        })
    }
    function act(args) { Quickshell.execDetached(["python3", control, ...args]) }
    // The text stays set after the notice hides, so it does not vanish mid-slide.
    property bool noticeShown: false
    function say(text) { notice = text; noticeShown = true; noticeTimer.restart() }
    Timer { id: noticeTimer; interval: 2600; onTriggered: s.noticeShown = false }

    // Volume / mic gauge, shown in the notification spot under the clock. Values stay set
    // after it hides so the closing slide still shows them.
    property bool osdShown: false
    property string osdIcon: "volume_up"
    property real osdValue: 0
    function osd(icon, value) { osdIcon = icon; osdValue = value; osdShown = true; osdTimer.restart() }
    Timer { id: osdTimer; interval: 1400; onTriggered: s.osdShown = false }

    // Notifications: every one is kept in the history until dismissed; popups are the
    // subset still on screen. Do-not-disturb hides popups except critical ones.
    readonly property var history: server.trackedNotifications.values
    property var popups: []
    property var arrivals: ({})
    property int unread: 0
    onStageChanged: if (stage === "notifs") unread = 0
    function drop(n) { popups = popups.filter(p => p !== n) }
    function clearAll() { for (const n of history.slice()) n.dismiss(); popups = [] }
    function since(n) {
        const m = Math.round((Date.now() - (arrivals[n.id] || Date.now())) / 60000)
        return m < 1 ? "à l’instant" : m < 60 ? m + " min" : Math.round(m / 60) + " h"
    }
    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        actionsSupported: true
        imageSupported: true
        onNotification: n => {
            n.tracked = true
            // A shell reload hands back the notifications it kept: history only, no new popup.
            if (n.lastGeneration) return
            s.arrivals = Object.assign({}, s.arrivals, { [n.id]: Date.now() })
            if (s.stage !== "notifs") s.unread++
            if (!adapter.dnd || n.urgency === NotificationUrgency.Critical) s.popups = [n, ...s.popups.filter(p => p !== n)].slice(0, 4)
        }
    }
}
