pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Games: what is installed, what is starting, what is being played and for how long.
Singleton {
    id: p
    readonly property string tool: Quickshell.shellDir + "/control/games.py"
    property var games: []
    property bool known: false
    function refresh() { reader.running = true }
    Timer { running: true; interval: 2500; onTriggered: p.refresh() }
    Process {
        id: reader
        command: ["python3", p.tool, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = JSON.parse(text || "[]")
                if (JSON.stringify(next) !== JSON.stringify(p.games)) p.games = next
                p.known = true
                if (!p.drawn && next.length) { p.drawn = true; painter.running = true }
            }
        }
    }
    function mark(g, key) { if (g) { marker.command = ["python3", tool, "mark", g.id, key]; marker.running = true } }
    Process { id: marker; onExited: p.refresh() }
    // Missing pictures, fetched once per start of the shell.
    property bool drawn: false
    Process { id: painter; command: ["python3", p.tool, "art"]; stdout: SplitParser { onRead: more.start() } onExited: p.refresh() }
    Timer { id: more; interval: 900; onTriggered: p.refresh() }

    // ---- starting
    property var pending: null
    property var before: []
    property real asked: 0
    readonly property var stores: /^(steam|steamwebhelper|heroic|com\.heroicgameslauncher\.hgl|lutris|net\.lutris\.lutris|zenity|yad|explorer\.exe|.*launcher.*)$/i
    readonly property var windows: Hyprland.toplevels.values.map(t => ({ a: Sea.address(t), c: t.wayland?.appId ?? "" }))
    function play(g) {
        if (!g || pending) return
        before = windows.map(w => w.a)
        pending = g
        asked = Date.now()
        Verre.sound("launch")
        const own = /^(app|rom):/.test(g.id)
        Verre.launch(own ? ["sh", "-c", 'command -v gamemoderun >/dev/null && exec gamemoderun "$@"; exec "$@"', "sh", ...g.run] : g.run)
        tired.restart()
        if (Verre.stage !== "games") Verre.open("games")
    }
    function letBe() { if (Verre.stage === "games") Verre.stage = "" }
    Timer { id: tired; interval: 90000; onTriggered: { if (p.pending) Verre.say(p.pending.name + " is taking its time"); p.pending = null; p.letBe() } }
    // The store wants something (a licence, a choice): it must not stay hidden behind us.
    Timer {
        id: storeAsks
        interval: 3500
        onTriggered: if (p.pending && p.windows.some(w => !p.before.includes(w.a) && p.stores.test(w.c))) p.letBe()
    }
    onWindowsChanged: {
        if (pending) {
            const w = windows.find(w => pending.class && w.c === pending.class) ?? windows.find(w => !before.includes(w.a) && w.c && !stores.test(w.c))
            if (w) begin(pending, w)
            else if (windows.some(w => !before.includes(w.a) && stores.test(w.c)) && !storeAsks.running) storeAsks.restart()
        } else if (!current) {
            // Started from the store itself.
            const w = windows.find(w => /^steam_app_\d+$/.test(w.c)), g = w && games.find(g => g.class === w.c)
            if (g) begin(g, w)
        }
        if (current && !windows.some(mine)) ending.running || ending.restart()
        else ending.stop()
    }

    // ---- playing
    property var current: null         // {game, address, class, since}
    readonly property bool playing: current !== null
    property bool paused: false
    signal arrived()
    function mine(w) { return w.a === current.address || (current.class && w.c === current.class) }
    function begin(g, w) {
        // Learned, to show how far along it is the next time.
        if (pending) Quickshell.execDetached(["python3", tool, "started", g.id, String(Date.now() - asked)])
        pending = null
        tired.stop()
        current = { game: g, address: w.a, class: /^steam_app_/.test(w.c) ? w.c : "", since: Date.now() }
        arrived()
        settle.restart()
    }
    // Gives its window the time to cover the screen before the curtain goes.
    Timer { id: settle; interval: 900; onTriggered: p.letBe() }
    // Many games close a first window and open another.
    Timer {
        id: ending
        interval: 5000
        onTriggered: {
            const c = p.current, next = p.windows.find(w => !p.before.includes(w.a) && w.a !== c.address && w.c && !p.stores.test(w.c) && !c.class)
            if (next) { p.current = Object.assign({}, c, { address: next.a }); return }
            const seconds = Math.round((Date.now() - c.since - interval) / 1000)
            p.paused = false
            p.current = null
            if (seconds < 60) return
            Quickshell.execDetached(["python3", p.tool, "played", c.game.id, String(seconds)])
            const missed = Verre.unread
            Verre.notify(c.game.name, "Played " + p.span(seconds / 60) + (missed ? " · " + missed + (missed > 1 ? " notifications" : " notification") + " waiting" : ""), false, c.game.cover)
            more.restart()
        }
    }
    function span(minutes) { const m = Math.round(minutes), h = Math.floor(m / 60); return h > 9 ? h + " h" : h ? h + " h " + String(m % 60).padStart(2, "0") : Math.max(1, m) + " min" }
    function ago(t) {
        const d = Math.floor((new Date().setHours(24, 0, 0, 0) / 1000 - t) / 86400)
        return !t ? "Never played" : d < 1 ? "Played today" : d < 2 ? "Played yesterday" : d < 14 ? "Played " + d + " days ago" : d < 60 ? "Played " + Math.round(d / 7) + " weeks ago" : d < 700 ? "Played " + Math.round(d / 30) + " months ago" : "Played " + Math.round(d / 365) + " years ago"
    }
    function quit() { Hyprland.toplevels.values.find(t => Sea.address(t) === current?.address)?.wayland?.close(); paused = false }

    // ---- controller: words from control/padwatch.py
    signal pushed(string name)
    property bool byPad: false
    readonly property bool listening: Verre.stage === "games" || paused
    // The PS or Xbox button, and Super+G.
    function summon() {
        if (playing) paused = !paused
        else if (Verre.stage === "games") Verre.stage = ""
        else Verre.open("games")
    }
    function pad(name) {
        byPad = true
        if (name !== "guide") pushed(name)
        else if (Verre.cfg.guide && (playing || games.length || Verre.stage === "games")) summon()
    }
    Binding { target: Verre; property: "playing"; value: p.playing }
}
