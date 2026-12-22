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
    readonly property var drawers: ["launcher", "clipboard", "walls", "power", "capture", "settings", "notifs", "overview", "system", "agents", "rewind", "mouth", "games", "guide"]
    readonly property bool modal: drawers.includes(stage)
    // Every screen has a frame; a drawer opens on one: where it was called from (a corner),
    // else the focused monitor (keys, IPC).
    property string stageScreen: ""
    readonly property string focusName: Hyprland.focusedMonitor?.name ?? screen?.name ?? ""
    function open(name, where) { stageScreen = where || focusName; stage = name }
    function toggle(name) { if (stage === name) stage = ""; else open(name) }
    // Close, then move. A closing drawer gives the keyboard back and Hyprland then focuses the
    // window that had it: an order sent before that was undone (4 times out of 14).
    function leave(order) { stage = ""; leaving.order = order; leaving.restart() }
    Timer { id: leaving; property string order; interval: 90; onTriggered: Hyprland.dispatch(order) }
    // Once the drawer has given the focus back.
    property var chore: null
    function later(what) { chore = what; choreTimer.restart() }
    Timer { id: choreTimer; interval: 180; onTriggered: s.chore?.() }
    signal lockNow()
    // A game or a controller in use holds the idle lock off (Session.qml).
    property bool idleHeld: false
    // A slider is held: hover drawers must not close under the pointer.
    property bool dragging: false
    property bool idle: false
    property bool playing: false       // a game has the screen: nothing else moves or speaks
    readonly property bool quiet: idle || playing

    // Water and glass, short and low. On at home unless switched off, elsewhere when switched on.
    readonly property bool audible: adapter.sounds === "on" || (adapter.sounds === "" && mode === "home")
    property var heard: ({})
    function sound(name, loud) {
        const now = Date.now()
        if (!audible || adapter.dnd || now - (heard[name] ?? 0) < (name === "tick" || name === "drop" ? 55 : 200)) return
        heard[name] = now
        Quickshell.execDetached(["pw-play", "--media-role=Notification", "--latency=30ms", "--volume=" + (.5 * (loud ?? 1)).toFixed(2), Quickshell.shellDir + "/sounds/" + name + ".wav"])
    }
    SystemClock { id: minutes; precision: SystemClock.Minutes }
    function nightHours(h) {
        const a = adapter.nightFrom, b = adapter.nightTo
        return a > b ? h >= a || h < b : h >= a && h < b
    }
    readonly property bool night: adapter.nightMode === "on" || (adapter.nightMode === "auto" && nightHours(minutes.hours))
    function toggleNight() {
        adapter.nightMode = adapter.nightMode !== "auto" ? "auto" : night ? "off" : "on"
        say(adapter.nightMode === "auto" ? "Night light: auto" : adapter.nightMode === "on" ? "Night light" : "Night light off")
    }

    // Workspaces each monitor owns (same table as hyprland-noctalia.lua).
    readonly property var ranges: ({ "DP-2": [1, 5], "HDMI-A-3": [1, 5], "DP-3": [6, 10], "HDMI-A-1": [11, 15] })

    // Thickness on screen: the frame swells while the workspace overview is open.
    readonly property real fillet: 26
    // Drawers were drawn for 1080 lines; a taller screen gets them somewhat larger.
    function scaleFor(height) { return adapter.size * Math.sqrt(Math.max(1080, height) / 1080) }
    property real frame: adapter.edge + (stage === "overview" ? 8 : 0)
    Behavior on frame { NumberAnimation { duration: s.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: s.spatial } }

    // Modes. Each remembers what was set while it was on, so a mode is tuned by using it.
    readonly property var modes: [
        { key: "home", name: "Home", icon: "home" }, { key: "work", name: "Work", icon: "work" },
        { key: "focus", name: "Focus", icon: "center_focus_strong" }, { key: "night", name: "Night", icon: "bedtime" }
    ]
    FileView { id: hostFile; path: "/etc/hostname"; blockLoading: true }
    readonly property string mode: modes.some(m => m.key === adapter.mode) ? adapter.mode : (hostFile.text().trim() === "work" ? "work" : "home")
    readonly property var modeKeys: ["edge", "accentLightness", "dnd", "nightMode", "wallpaper", "wallpaperThumb", "live", "liveKind"]
    readonly property var modeDefaults: ({
        focus: { edge: 4, dnd: true }, night: { dnd: true, nightMode: "on", accentLightness: .58 },
        home: { dnd: false, nightMode: "auto" }, work: { dnd: false, nightMode: "auto" }
    })
    function setMode(key) {
        if (key === mode || !modes.some(m => m.key === key)) return
        const now = {}
        for (const k of modeKeys) now[k] = adapter[k]
        const kept = Object.assign({}, adapter.presets, { [mode]: now })
        // First time in a mode: start from the everyday one, not from Focus or Night.
        const base = kept.work || kept.home || now
        const next = Object.assign({}, base, modeDefaults[key], kept[key])
        adapter.presets = kept
        adapter.mode = key
        // Modes saved before moving wallpapers existed have none.
        for (const k of modeKeys) if (next[k] !== undefined || k.startsWith("live")) adapter[k] = next[k] ?? ""
        say(modes.find(m => m.key === key).name + " mode")
    }
    function nextMode() { setMode(modes[(modes.findIndex(m => m.key === mode) + 1) % modes.length].key) }

    // Timer: its end is saved, so it survives a restart of the shell.
    readonly property bool timing: adapter.timerEnd > 0
    property real timerLeft: 0
    function startTimer(minutes) {
        adapter.timerSpan = minutes * 60000
        adapter.timerEnd = Date.now() + adapter.timerSpan
        tick()
        say("Timer · " + minutes + " min")
    }
    function stopTimer() { adapter.timerEnd = 0 }
    function tick() {
        timerLeft = Math.max(0, adapter.timerEnd - Date.now())
        if (timerLeft > 0) return
        stopTimer()
        notify("Time’s up", Math.round(adapter.timerSpan / 60000) + " minutes are over")
    }
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: s.timing; onTriggered: s.tick() }
    // Through our own server; critical, so it stays on screen and passes do-not-disturb.
    function notify(title, body, urgent, picture) {
        Quickshell.execDetached(["busctl", "--user", "call", "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
            "org.freedesktop.Notifications", "Notify", "susssasa{sv}i", "Verre", "0", "", title, body, "0", ...(picture ? ["2", "image-path", "s", picture] : ["1"]), "urgency", "y", urgent === false ? "1" : "2", "0"])
    }

    // Long jobs, drawn as a line of light along the frame: `verre progress 40 "Build"`.
    // value 0..100, or -1 when the length is unknown.
    property var tasks: ({})
    readonly property var task: Object.values(tasks).sort((a, b) => b.at - a.at)[0] ?? null
    function progress(id, value, label) {
        const next = Object.assign({}, tasks)
        // Over, without a word: whoever asked says it.
        if (value === null) { delete next[id]; tasks = next; return }
        if (value >= 100 || value < -1) {
            delete next[id]
            say((label || id) + (value >= 100 ? " · done" : " · failed"))
            pulse(value < -1)
        } else next[id] = { value, label, at: Date.now() }
        tasks = next
    }
    // A job that stopped reporting was killed: do not leave its line up for ever.
    Timer {
        interval: 60000; repeat: true; running: s.task !== null
        onTriggered: {
            const kept = {}
            for (const id in s.tasks) if (Date.now() - s.tasks[id].at < 600000) kept[id] = s.tasks[id]
            s.tasks = kept
        }
    }
    signal pulse(bool bad)

    // The glass is lit from where the sun is: left in the morning, above at noon, right at dusk.
    readonly property vector2d sun: {
        const h = minutes.hours + minutes.minutes / 60, a = Math.PI * (h - 6) / 12
        const day = h > 6.5 && h < 19.5, x = day ? -Math.cos(a) : -.55, y = day ? -Math.max(.45, Math.sin(a)) : -.85
        const n = Math.hypot(x, y)
        return Qt.vector2d(x / n, y / n)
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
            property real size: 1          // of drawers and what is in them
            property real accentLightness: .76
            property real speed: 1
            property string face: "Google Sans Flex"
            property string wallpaper: ""
            // 400x225 thumbnail of the wallpaper: colours come from it (~3 ms to decode
            // against 0.2-0.45 s for a large original), so a preview recolours at once.
            property string wallpaperThumb: ""
            property var before: ({})      // the wallpaper before this one
            property var launches: ({})
            property bool dnd: false
            // Blue-light filter: "auto" follows the hours below, "on"/"off" force it.
            property string nightMode: "auto"
            property int nightFrom: 18
            property int nightTo: 7
            property int nightTemp: 3000
            property string mode: ""
            property var presets: ({})
            property bool wave: true
            // Light on the edge of the frame and drawers, 0 = plain black.
            property real gleam: .5
            property bool bead: true
            property bool physics: true
            property bool agents: true
            property bool history: true
            property bool inbox: true
            // New windows pour out of the frame.
            property bool pour: true
            property bool wobble: true     // windows bend while they are dragged
            property string sounds: ""      // "" by mode, on, off
            property bool guide: true        // the PS button calls the games
            property bool rain: true
            property string place: "48.85, 2.35"
            // Moving wallpaper over the still one: a video file, or a Wallpaper Engine folder.
            property string live: ""
            property string liveKind: ""   // video | engine
            property string liveShot: ""
            property bool lyrics: true
            property real timerEnd: 0
            property real timerSpan: 0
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
    function preview(item, where, x, y) {
        previewFile.setText((item ? [item.path, item.screen, where, (x ?? .5).toFixed(3), (y ?? .5).toFixed(3)].join("\t") : "") + "\n")
        previewThumb = item ? item.thumb : ""
    }
    Component.onCompleted: preview(null)

    ColorQuantizer {
        id: swatches
        // The previewed picture recolours the shell as if it were applied.
        readonly property string path: s.previewThumb || adapter.wallpaperThumb || adapter.wallpaper
        source: path ? "file://" + path : ""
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
    // Text written elsewhere, without its pictures: Qt crashes on one it cannot open, and fetches
    // the others from wherever they point to.
    function wordsOnly(text) { return String(text ?? "").replace(/!\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/!\[/g, "[").replace(/<\s*img/gi, "<x") }
    function ms(n) { return Math.round(n / Math.max(.25, adapter.speed)) }

    // Apps get their own scope: restarting the shell must not kill what it launched.
    property real launched: 0          // when the launcher last started something: it comes from there
    function launch(command, workdir) {
        launched = Date.now()
        Quickshell.execDetached({
            command: ["systemd-run", "--user", "--scope", "--collect", "--quiet", "--slice=app.slice", ...command],
            workingDirectory: workdir || s.home
        })
    }
    function act(args) { Quickshell.execDetached(["python3", control, ...args]) }
    // The text stays set after the notice hides, so it does not vanish mid-slide.
    property bool noticeShown: false
    // With something to take back, it waits longer and carries a button.
    property var noticeUndo: null
    function say(text, undo) { notice = text; noticeUndo = undo ?? null; noticeShown = true; noticeTimer.interval = undo ? 9000 : 2600; noticeTimer.restart() }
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
    signal falling(var land)
    function arrive(n) {
        const show = () => popups = [n, ...popups.filter(p => p !== n)].slice(0, 4)
        // Falling takes a moment, in which it may have been closed. Asked only then: the history
        // does not hold a notification yet while it is being announced.
        if (adapter.physics && !popups.length) falling(() => { if (history.includes(n)) show() })
        else show()
    }
    function drop(n) { popups = popups.filter(p => p !== n) }
    function clearAll() { for (const n of history.slice()) n.dismiss(); popups = [] }
    function since(n) {
        const m = Math.round((Date.now() - (arrivals[n.id] || Date.now())) / 60000)
        return m < 1 ? "now" : m < 60 ? m + " min" : Math.round(m / 60) + " h"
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
            if (!adapter.dnd || n.urgency === NotificationUrgency.Critical) s.pulse(n.urgency === NotificationUrgency.Critical)
            if (s.playing) return     // told when the game ends
            if (!adapter.dnd || n.urgency === NotificationUrgency.Critical) s.arrive(n)
        }
    }
}
