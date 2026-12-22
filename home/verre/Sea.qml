pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

// The liquid behind every frame: waves, beads that stick to it or fly, the rain on it. One desktop-wide space, so things cross from one monitor to the next.
Singleton {
    id: sea
    readonly property var cfg: Verre.cfg
    property real now: 0

    // ---- waves
    property var waves: []             // {x, y, at, height}
    function splash(x, y, height, silent) {
        if (!cfg.physics) return
        if (!silent && height > 5) Verre.sound("drop", Math.min(1, height / 12))
        now = Date.now()
        waves = [{ x, y, at: now, height }, ...waves].slice(0, 4)
    }
    function wavesFor(ox, oy) { return waves.map(w => Qt.vector4d(w.x - ox, w.y - oy, Math.max(.001, (now - w.at) / 1000), w.height)) }

    // ---- flight
    property var flying: ({})          // id -> {x, y, vx, vy, floor?, land?}
    readonly property bool restless: waves.length > 0 || Object.keys(flying).length > 0
    Timer {
        interval: 14; repeat: true; running: sea.restless
        onTriggered: {
            const t = Date.now(), dt = Math.min(.04, (t - sea.now) / 1000)
            sea.now = t
            if (sea.waves.some(w => t - w.at > 2400)) sea.waves = sea.waves.filter(w => t - w.at <= 2400)
            sea.step(dt)
        }
    }
    function screenAt(x, y) { return Quickshell.screens.find(s => x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height) }
    function toss(id, x, y, vx, vy) { now = Date.now(); flying = Object.assign({}, flying, { [id]: { x, y, vx, vy } }) }
    // A drop that falls straight down to `floor`, then calls `land`.
    function fall(x, y, floor, land) { now = Date.now(); flying = Object.assign({}, flying, { ["fall:" + now + Math.random()]: { x, y, vx: 0, vy: 60, floor, land } }) }
    function step(dt) {
        const next = {}
        let moved = false
        for (const id in flying) {
            const f = Object.assign({}, flying[id])
            moved = true
            if (f.floor !== undefined) {
                f.vy += 5200 * dt; f.y += f.vy * dt
                if (f.y >= f.floor) { splash(f.x, f.floor, 7); f.land?.(); continue }
                next[id] = f
                continue
            }
            const from = screenAt(f.x, f.y) ?? Quickshell.screens[0], drag = Math.exp(-1.1 * dt)
            f.vx *= drag; f.vy *= drag
            if (Math.hypot(f.vx, f.vy) < 420) {
                // Out of breath: the nearest edge draws it in.
                const e = nearest(from, f.x, f.y), pull = 5200 * dt
                f.vx += (e.side === "left" ? -1 : e.side === "right" ? 1 : 0) * pull
                f.vy += (e.side === "top" ? -1 : e.side === "bottom" ? 1 : 0) * pull
            }
            f.x += f.vx * dt; f.y += f.vy * dt
            if (screenAt(f.x, f.y)) { next[id] = f; continue }
            // Past the last screen in that direction: it sticks there.
            const x = Math.max(from.x + 1, Math.min(from.x + from.width - 1, f.x)), y = Math.max(from.y + 1, Math.min(from.y + from.height - 1, f.y))
            stick(id, from, nearest(from, x, y))
            splash(x, y, Math.min(16, 6 + Math.hypot(f.vx, f.vy) / 260))
        }
        if (moved) flying = next
    }
    function nearest(s, x, y) {
        const d = { left: x - s.x, right: s.x + s.width - x, top: y - s.y, bottom: s.y + s.height - y }
        const side = Object.keys(d).reduce((a, b) => d[b] < d[a] ? b : a)
        return { side, at: side === "left" || side === "right" ? (y - s.y) / s.height : (x - s.x) / s.width }
    }

    // ---- where beads live
    property var places: ({})          // id -> {screen, side, at}, when put somewhere by hand
    function stick(id, s, e) { places = Object.assign({}, places, { [id]: { screen: s.name, side: e.side, at: Math.max(.06, Math.min(.94, e.at)) } }) }

    // Windows put away: they stay in a hidden workspace, so nothing is lost if the shell dies.
    readonly property string deep: "special:verre"
    function address(t) { return t.address.startsWith("0x") ? t.address : "0x" + t.address }
    readonly property var sunk: Hyprland.toplevels.values.filter(t => t.workspace?.name === deep).map(t => ({
        id: "win:" + address(t), kind: "window", window: t, name: t.title, app: t.wayland?.appId ?? t.lastIpcObject?.class ?? ""
    }))
    property bool giving: false        // a file of ours is being dragged out
    property var pending: ({})         // ids still melting: their bead waits for them

    // Put the active window away; the panel of its monitor plays it.
    signal sinkNow(var info)
    function sinkActive() { active.running = true }
    Process {
        id: active
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { const w = JSON.parse(text); if (w.address && w.workspace.name !== sea.deep) sea.sinkNow(w) } catch (e) {} } }
    }
    signal riseNow(var item)

    // Every new window pours out of the frame. The compositor hides it the moment it opens, with a
    // tag and a rule, so it has the keyboard at once and its place in the layout; it also shows it
    // again by itself after a second, whatever happens here. The rule keeps it from bending too:
    // Hyprland takes the picture of a bending window in the wrong place, and half of it is missing.
    signal pourNow(string address, int monitor, rect place)
    readonly property string pouring: 'if verre_open then verre_open:remove() end '
        + 'verre_rule = hl.window_rule({ name = "verre-emerging", match = { tag = "verre-emerging" }, opacity = "0 override 0 override 0 override", no_anim = true, no_shadow = true, no_wobble = true, border_size = 0 }) '
        + 'verre_open = ' + (cfg.pour ? 'hl.on("window.open", function(w) '
        + 'local s, m = w.size, w.monitor '
        // Menus and toasts are too small; games and players keep their direct path to the screen.
        + 'if not m or s.x < 240 or s.y < 140 or w.fullscreen ~= 0 or w.content_type == "game" then return end '
        + 'if w.class:match("^steam_app_") or w.class:match("%.exe$") or w.class == "gamescope" then return end '
        + 'if not w.workspace or not m.active_workspace or w.workspace.id ~= m.active_workspace.id then return end '
        + 'local a = "address:" .. w.address '
        + 'hl.dispatch(hl.dsp.window.tag({ window = a, tag = "+verre-emerging" })) '
        + 'hl.timer(function() if hl.get_window(a) then hl.dispatch(hl.dsp.window.tag({ window = a, tag = "-verre-emerging" })) end end, { timeout = 1600, type = "oneshot" }) '
        + 'hl.dispatch(hl.dsp.event("verre-open," .. w.address .. "," .. m.id .. "," .. w.at.x .. "," .. w.at.y .. "," .. s.x .. "," .. s.y)) end)' : 'nil')
    readonly property string gait: {
        const d = n => (n / Math.max(.25, cfg.speed)).toFixed(2), leaf = (name, time, curve, style) => 'hl.animation({ leaf = "' + name + '", enabled = true, speed = ' + d(time) + ', bezier = "' + curve + '"' + (style ? ', style = "' + style + '"' : '') + ' }) '
        return 'hl.curve("verreSpring", { type = "bezier", points = { { 0.38, 1.12 }, { 0.22, 1 } } }) hl.curve("verreSoft", { type = "bezier", points = { { 0.2, 0.8 }, { 0.1, 1 } } }) hl.curve("verreAway", { type = "bezier", points = { { 0.3, 0 }, { 0.8, 0.15 } } }) '
            + leaf("windowsMove", 4.2, "verreSpring") + leaf("windowsIn", 3.6, "verreSpring", "popin 86%") + leaf("windowsOut", 2.4, "verreAway", "popin 82%")
            + leaf("fadeIn", 2, "verreSoft") + leaf("fadeOut", 2.2, "verreAway") + leaf("border", 4, "verreSoft") + leaf("workspaces", 4.4, "verreSoft", "slide")
            + 'hl.config({ decoration = { wobble = { enabled = ' + (cfg.wobble ? "true" : "false") + ', stiffness = 170, damping = 11, intensity = 0.4 } } })'
    }
    onGaitChanged: teach.restart()
    onPouringChanged: teach.restart()
    // Screenshots a previous run of the shell left behind.
    Component.onCompleted: { teach.restart(); Quickshell.execDetached(["sh", "-c", 'rm -f -- "$XDG_RUNTIME_DIR"/verre-shot-*.png']) }
    // A reload of the compositor's config forgets it.
    Timer { id: teach; interval: 200; onTriggered: Quickshell.execDetached(["hyprctl", "eval", sea.pouring + " " + sea.gait]) }
    function seen(address) { Quickshell.execDetached(["hyprctl", "eval", 'local a = "address:' + address + '"; if hl.get_window(a) then hl.dispatch(hl.dsp.window.tag({ window = a, tag = "-verre-emerging" })) end']) }
    Connections {
        target: Hyprland
        // The minimise button of a program does the same as the key.
        function onRawEvent(event) {
            if (event.name === "configreloaded") teach.restart()
            if (event.name === "custom" && event.data.startsWith("verre-open,")) {
                const [, who, m, x, y, w, h] = event.data.split(",")
                sea.pourNow(who, +m, Qt.rect(+x, +y, +w, +h))
            }
            if (event.name !== "minimized") return
            const [who, on] = event.data.split(",")
            if (on === "1") { lookup.command = ["hyprctl", "clients", "-j"]; lookup.who = "0x" + who.replace(/^0x/, ""); lookup.running = true }
        }
    }
    Process {
        id: lookup
        property string who
        stdout: StdioCollector { onStreamFinished: { try { const w = JSON.parse(text).find(c => c.address === lookup.who); if (w && w.workspace.name !== sea.deep) sea.sinkNow(w) } catch (e) {} } }
    }
    // The day's memory, for Rewind.
    Process { running: sea.cfg.history; command: ["python3", Quickshell.shellDir + "/control/history.py", "watch"] }

    // Files, texts and pictures given to the frame.
    FileView {
        id: pocketFile
        path: Verre.home + "/.local/state/verre/pocket.json"
        printErrors: false
        JsonAdapter { id: pocketData; property var items: [] }
        onAdapterUpdated: writeAdapter()
    }
    readonly property var pocket: pocketData.items
    function keep(items) { pocketData.items = [...pocketData.items.filter(p => !items.some(i => i.id === p.id)), ...items].slice(-6) }
    // Screenshots just taken: in memory only, gone after three minutes, never written to the pocket.
    property var fresh: []
    signal caught(string screen, rect area, var item)
    function glimpse(path, screen, from) {
        const item = { id: "shot:" + path, path, name: "Screenshot · drag it out", kind: "picture", until: Date.now() + 180000 }
        pending = Object.assign({}, pending, { ["shot:" + path]: true })
        const old = fresh.slice(2)
        for (const o of old) Quickshell.execDetached(["rm", "-f", "--", o.path])
        fresh = [item, ...fresh.slice(0, 2)]
        caught(screen, from, item)
    }
    Timer {
        interval: 5000; repeat: true; running: sea.fresh.length > 0
        onTriggered: {
            const now = Date.now(), old = sea.fresh.filter(f => f.until < now)
            if (!old.length || sea.giving) return
            for (const o of old) Quickshell.execDetached(["rm", "-f", "--", o.path])
            sea.fresh = sea.fresh.filter(f => f.until >= now)
        }
    }
    function forget(id) {
        const f = fresh.find(f => f.id === id)
        if (f) { Quickshell.execDetached(["rm", "-f", "--", f.path]); fresh = fresh.filter(x => x !== f); return }
 pocketData.items = pocketData.items.filter(p => p.id !== id) }

    // Coding agents on the T3 server.
    property var agents: []
    Process {
        id: scout
        running: sea.cfg.agents
        command: ["python3", Quickshell.shellDir + "/control/agents.py"]
        stdout: SplitParser { onRead: line => sea.meet(JSON.parse(line)) }
        onExited: again.restart()
    }
    Timer { id: again; interval: 60000; onTriggered: if (sea.cfg.agents) scout.running = true }
    property string agentShown: ""
    // ---- a sentence about the windows, understood by the relay
    readonly property bool canAsk: askable.text().includes("token")
    FileView { id: askable; path: Verre.home + "/.config/verre/agents.json"; printErrors: false; blockLoading: true }
    property bool wishing: false
    function wish(text) {
        if (wishing || !text.trim()) return
        const apps = {}
        for (const a of DesktopEntries.applications.values) if (!a.noDisplay && !a.runInTerminal) apps[a.name] = Array.from(a.command)
        wisher.said = JSON.stringify({ text, apps })
        wishing = true
        Verre.progress("wish", -1, "Wish")
        wisher.running = true
    }
    Process {
        id: wisher
        property string said
        command: ["python3", Quickshell.shellDir + "/control/ask.py", "wish"]
        stdinEnabled: true
        onStarted: { write(said); stdinEnabled = false }
        onExited: stdinEnabled = true
        stdout: StdioCollector {
            onStreamFinished: {
                let got = {}
                try { got = JSON.parse(text) } catch (e) { got = { error: "No answer" } }
                sea.wishing = false
                Verre.progress("wish", null)
                for (const s of got.shell ?? []) s[0] === "mode" ? Verre.setMode(s[1]) : Verre.startTimer(s[1])
                Verre.say(got.error ?? got.say, got.undo ? () => Quickshell.execDetached(["python3", Quickshell.shellDir + "/control/ask.py", "undo", String(got.undo)]) : null)
            }
        }
    }
    function meet(list) {
        const before = {}
        for (const a of agents) before[a.id] = a.state
        agents = list
        for (const a of list) if (a.state !== before[a.id] && a.state !== "running" && before[a.id]) Verre.pulse(a.state === "failed")
    }
    // Around the frame in darts, with rests between: gliding all the time redrew the screen all
    // the time (18 % of an integrated GPU while an agent worked).
    property real lap: 0
    property real from: 0
    property real dart: 1
    readonly property bool working: cfg.agents && !Verre.quiet && agents.some(a => a.state === "running")
    Timer { interval: 7000; repeat: true; triggeredOnStart: true; running: sea.working; onTriggered: { sea.from = sea.lap; sea.dart = 0 } }
    Timer {
        interval: 33; repeat: true; running: sea.dart < 1
        onTriggered: {
            sea.dart = Math.min(1, sea.dart + 33 / 1100)
            const t = sea.dart
            sea.lap = (sea.from + .035 * t * t * (3 - 2 * t)) % 1
        }
    }

    readonly property var items: [
        ...sunk,
        ...[...fresh, ...pocket].map(p => ({ id: p.id, kind: "file", file: p, name: p.name })),
        ...(cfg.agents ? agents.map(a => ({ id: "agent:" + a.id, kind: "agent", agent: a, name: a.title })) : [])
    ].slice(0, 10)
    // Side by side until moved: windows at the bottom, files low on the right, agents on top.
    function spot(item, main) {
        const put = places[item.id]
        if (put && Quickshell.screens.some(s => s.name === put.screen)) return put
        const peers = items.filter(i => i.kind === item.kind && !places[i.id]), i = peers.findIndex(p => p.id === item.id), n = peers.length
        if (item.kind === "window") return { screen: main.name, side: "bottom", at: .5 + (i - (n - 1) / 2) * 52 / main.width }
        if (item.kind === "file") return { screen: main.name, side: "right", at: .68 + i * 52 / main.height }
        if (item.agent.state === "running") return { screen: main.name, side: "lap", at: (lap + i / Math.max(1, n)) % 1 }
        return { screen: main.name, side: "top", at: .5 + (i + .5) * 60 / main.width }
    }

    // ---- Alt+Tab: windows by last use
    property var recent: []
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() { const t = Hyprland.activeToplevel; if (t) sea.recent = [sea.address(t), ...sea.recent.filter(a => a !== sea.address(t))].slice(0, 60) }
    }
    property bool flipping: false
    property var flipList: []
    property int flipAt: 0
    function flip(n) {
        if (Verre.modal) return
        if (!flipping) {
            const rank = t => { const i = recent.indexOf(address(t)); return i < 0 ? 999 : i }
            flipList = Hyprland.toplevels.values.filter(t => t.workspace && t.workspace.name !== deep && t.wayland).sort((a, b) => rank(a) - rank(b))
            if (flipList.length < 2) return
            // On an empty workspace no window is in use: the first is the last one used.
            flipAt = Hyprland.activeToplevel && address(Hyprland.activeToplevel) === address(flipList[0]) ? 0 : -1
            flipping = true
            Hyprland.refreshToplevels()
        } else Verre.sound("tick")
        flipAt = (flipAt + n + flipList.length) % flipList.length
        forgotten.restart()
    }
    // Alt let go.
    function land(go) {
        if (!flipping) return
        const t = flipList[flipAt]
        flipping = false
        forgotten.stop()
        if (go && t) Hyprland.dispatch('hl.dsp.focus({ window = "address:' + address(t) + '" })')
    }
    Timer { id: forgotten; interval: 12000; onTriggered: sea.land(false) }

    // ---- shaking a window stirs the liquid. Asked only while a window is being dragged.
    property bool grabbing: false
    property var trail: null
    onGrabbingChanged: { trail = null; if (grabbing) probe.running = true }
    Process {
        id: probe
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let w = null
                try { w = JSON.parse(text) } catch (e) { return }
                if (!w?.at || !sea.grabbing) return
                const t = Date.now(), x = w.at[0] + w.size[0] / 2, y = w.at[1] + w.size[1] / 2, o = sea.trail
                if (o) {
                    const dt = Math.max(.02, (t - o.t) / 1000), vx = (x - o.x) / dt, vy = (y - o.y) / dt
                    const jolt = Math.hypot(vx - o.vx, vy - o.vy)
                    if (jolt > 1500 && t - o.hit > 170) { sea.splash(x, y, Math.min(13, jolt / 420)); o.hit = t }
                    sea.trail = { x, y, t, vx, vy, hit: o.hit }
                } else sea.trail = { x, y, t, vx: 0, vy: 0, hit: 0 }
            }
        }
    }
    Timer { interval: 45; repeat: true; running: sea.grabbing; onTriggered: if (!probe.running) probe.running = true }

    IdleMonitor { id: away; timeout: 90 }
    Binding { target: Verre; property: "idle"; value: away.isIdle }

    // ---- rain: only the place in the settings is asked about, by default the time zone's city.
    property real rain: 0
    property real seed: 1
    Timer { interval: 900000; repeat: true; triggeredOnStart: true; running: sea.cfg.rain; onTriggered: sea.look() }
    function look() {
        const [lat, lon] = cfg.place.split(","), ask = new XMLHttpRequest()
        ask.onreadystatechange = () => {
            if (ask.readyState !== XMLHttpRequest.DONE || ask.status !== 200) return
            const mm = JSON.parse(ask.responseText).current?.precipitation ?? 0
            sea.rain = mm > 0 ? Math.min(.75, .22 + mm * .25) : 0
        }
        ask.open("GET", "https://api.open-meteo.com/v1/forecast?current=precipitation&latitude=" + encodeURIComponent(lat.trim()) + "&longitude=" + encodeURIComponent(lon.trim()))
        ask.send()
    }
    // New drops every 40 s: they grow, hang there, let go. Still in between.
    SequentialAnimation {
        running: sea.cfg.rain && sea.rain > 0 && !Verre.quiet
        loops: Animation.Infinite
        onStopped: sea.seed = 1
        NumberAnimation { target: sea; property: "seed"; from: 1; to: 1.4; duration: 2600 }
        PauseAnimation { duration: 34000 }
        ScriptAction { script: { const s = Quickshell.screens[Math.floor(Math.random() * Quickshell.screens.length)]; sea.fall(s.x + s.width * (.15 + .7 * Math.random()), s.y + 10, s.y + s.height - cfg.edge, null) } }
        NumberAnimation { target: sea; property: "seed"; to: 1.999; duration: 1600 }
        ScriptAction { script: sea.turn++ }
    }
    property int turn: 0
    readonly property real drops: seed + turn

    // ---- the frame takes what other devices send
    property var devices: []
    Process { id: ask; command: ["python3", Quickshell.shellDir + "/control/pocket.py", "targets"]; stdout: StdioCollector { onStreamFinished: { try { sea.devices = JSON.parse(text || "[]") } catch (e) {} } } }
    function findDevices() { ask.running = true }
    Process {
        id: inbox
        running: sea.cfg.inbox
        command: ["python3", Quickshell.shellDir + "/control/pocket.py", "inbox"]
        stdout: SplitParser {
            onRead: line => {
                const item = JSON.parse(line), s = Verre.screen
                sea.fall(s.x + s.width - cfg.edge, s.y + 10, s.y + s.height * .68, () => sea.keep([item]))
                Verre.say("Received · " + item.name)
            }
        }
        onExited: later.restart()
    }
    Timer { id: later; interval: 300000; onTriggered: if (sea.cfg.inbox) inbox.running = true }
    Process {
        id: adder
        stdout: StdioCollector { onStreamFinished: { const got = JSON.parse(text || "[]"); if (got.length) sea.keep(got) } }
    }
    function swallow(values) { adder.command = ["python3", Quickshell.shellDir + "/control/pocket.py", "add", ...values]; adder.running = true }
    Process {
        id: sender
        property string to
        stderr: StdioCollector { id: sendError }
        onExited: code => {
            Verre.progress("send", code ? -2 : 100, "Sent to " + to)
            if (code && /denied|operator/i.test(sendError.text)) Verre.say("Tailscale needs: tailscale set --operator=$USER")
        }
    }
    function sendTo(device, paths) {
        if (sender.running || !paths.length) return
        sender.to = device
        sender.command = ["python3", Quickshell.shellDir + "/control/pocket.py", "send", device, ...paths]
        sender.running = true
        Verre.progress("send", -1, "Sending to " + device)
    }
}
