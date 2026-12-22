import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Top drawer: one field for apps, open windows, files, sums, the clipboard and shell actions.
Item {
    id: l
    property bool active: false
    anchors.fill: parent
    // Height the drawer should take: field, then one row per match (one row for "no match").
    // At rest, the eight most used as tiles.
    readonly property bool resting: query === ""
    readonly property real wanted: resting ? 18 + 46 + 14 + 2 * 112 + 14 : 18 + 46 + 10 + Math.max(1, list.count) * 52 + Math.max(0, list.count - 1) * 2 + 18
    property int extra: 0                  // which of the row's own actions is picked, 0 = the row
    onActiveChanged: if (active) { field.text = ""; list.currentIndex = 0; list.at = 0; field.input.forceActiveFocus(); clips.running = true }

    readonly property var apps: DesktopEntries.applications.values.filter(a => !a.noDisplay)
    function used(a) { return Verre.cfg.launches[a.id] || 0 }
    function words(name, q) {
        name = name.toLowerCase()
        return name.startsWith(q) ? 6 : name.split(/[\s\-_.’']+/).some(w => w.startsWith(q)) ? 5 : name.includes(q) ? 4 : 0
    }
    function score(a, q) {
        if (!q) return 1
        const direct = words(a.name, q)
        if (direct) return direct
        const extra = [a.genericName, a.id, ...(a.keywords || [])].join(" ").toLowerCase()
        if (extra.includes(q)) return 3
        let i = 0
        for (const c of a.name.toLowerCase()) if (c === q[i]) i++
        return i === q.length ? 2 : 0
    }
    function start(app) {
        const counts = Object.assign({}, Verre.cfg.launches)
        counts[app.id] = (counts[app.id] || 0) + 1
        Verre.cfg.launches = counts
        Verre.launch(app.runInTerminal ? ["kitty", "-e", ...app.command] : app.command, app.workingDirectory)
    }

    readonly property var actions: [
        { name: "Lock", glyph: "lock", go: () => Verre.lockNow() },
        { name: "Sleep", glyph: "bedtime", go: () => Verre.act(["suspend"]) },
        { name: "Power", glyph: "power_settings_new", go: () => Verre.open("power") },
        { name: "Screenshot region", glyph: "screenshot_region", go: () => shoot.restart() },
        { name: "Screenshot and video", glyph: "photo_camera", go: () => Verre.open("capture") },
        { name: "Night light", glyph: "nights_stay", go: () => Verre.toggleNight() },
        { name: "Do not disturb", glyph: "notifications_off", go: () => Verre.cfg.dnd = !Verre.cfg.dnd },
        { name: "Notifications and calendar", glyph: "calendar_month", go: () => Verre.open("notifs") },
        { name: "Wallpapers", glyph: "wallpaper", go: () => Verre.open("walls") },
        { name: "Workspaces and windows", glyph: "grid_view", go: () => Verre.open("overview") },
        { name: "Clipboard", glyph: "content_paste", go: () => Verre.open("clipboard") },
        { name: "System", glyph: "monitoring", go: () => Verre.open("system") },
        { name: "Put this window away", glyph: "water_drop", go: () => Verre.later(() => Sea.sinkActive()) },
        { name: "Rewind the day", glyph: "history", go: () => Verre.open("rewind") },
        { name: "Keys and gestures", glyph: "keyboard", go: () => Verre.open("guide") },
        { name: "Games", glyph: "stadia_controller", go: () => Verre.open("games") },
        { name: "Agents", glyph: "forum", go: () => Verre.open("agents") },
        { name: "Shell settings", glyph: "tune", go: () => Verre.open("settings") },
        ...Verre.modes.map(m => ({ name: m.name + " mode", glyph: m.icon, go: () => Verre.setMode(m.key) }))
    ]
    // The frozen picture must not hold the closing drawer.
    Timer { id: shoot; interval: 340; onTriggered: Verre.shootNow() }

    // Digits and operators only reach the evaluator, never names.
    function sum(text) {
        const t = text.replace(/\s/g, "").replace(/,/g, ".").replace(/×|x/g, "*").replace(/÷/g, "/").replace(/(\d+(?:\.\d+)?)%/g, "($1/100)").replace(/\^/g, "**")
        if (!/^[\d.+\-*/()]+$/.test(t) || !/\d[)]*[+\-*/]+[(\-]*[\d.]/.test(t)) return null
        try {
            const v = Function("return (" + t + ")")()
            return typeof v === "number" && isFinite(v) ? String(+v.toPrecision(12)) : null
        } catch (e) { return null }
    }

    property var pasted: []
    Process {
        id: clips
        command: ["python3", Verre.control, "clips"]
        stdout: StdioCollector { onStreamFinished: l.pasted = JSON.parse(text || "[]").filter(i => !i.image) }
    }
    property var files: ({ q: "", list: [] })
    Timer {
        id: pause
        interval: 140
        onTriggered: {
            finder.running = false
            finder.q = l.query
            finder.command = ["fd", "--fixed-strings", "--max-results", "4", "--max-depth", "7", "--one-file-system",
                "--exclude", "node_modules", "--", l.query, Verre.home]
            finder.running = l.query.length > 2
        }
    }
    Process {
        id: finder
        property string q
        stdout: StdioCollector { onStreamFinished: l.files = { q: finder.q, list: text.split("\n").filter(p => p) } }
    }

    readonly property string query: field.text.trim().toLowerCase()
    onQueryChanged: pause.restart()
    readonly property var results: {
        const q = query, out = []
        for (const a of apps) {
            const s = score(a, q)
            if (s) out.push({ s: s * 10 + 2, n: used(a), name: a.name, sub: a.genericName || a.comment || "", icon: Quickshell.iconPath(a.icon, true), glyph: "apps", go: () => l.start(a), extras: Array.from(a.actions ?? []).slice(0, 2).map(x => ({ name: x.name, go: () => Verre.launch(x.command, a.workingDirectory) })) })
        }
        if (q) {
            const total = sum(q), minutes = /^(?:timer )?(\d{1,3}) ?min(?:utes?)?$/.exec(q)
            if (total !== null) out.push({ s: 200, name: total, sub: "Enter copies the result", glyph: "calculate", go: () => { Quickshell.execDetached(["wl-copy", "--", total]); Verre.say("Copied") } })
            if (minutes) out.push({ s: 200, name: "Timer · " + minutes[1] + " min", sub: "Runs along the frame", glyph: "timer", go: () => Verre.startTimer(+minutes[1]) })
            for (const g of Play.games) { const s = words(g.name, q); if (s) out.push({ s: s * 10 + 3, name: g.name, sub: "Game · " + g.source + (g.minutes ? " · " + Play.span(g.minutes) : ""), icon: g.cover ? "file://" + g.cover : "", glyph: g.cover ? "" : "stadia_controller", go: () => Play.play(g) }) }
            for (const a of actions) { const s = words(a.name, q); if (s) out.push({ s: s * 10, name: a.name, sub: "Verre", glyph: a.glyph, go: a.go }) }
            for (const t of Hyprland.toplevels.values) {
                const s = Math.max(words(t.title, q), words(t.wayland?.appId ?? "", q))
                if (s) out.push({ s: s * 10 + 1, name: t.title, sub: t.workspace?.name === Sea.deep ? "Window · in the frame" : "Window · workspace " + (t.workspace?.name ?? "").replace(/^special:/, ""), glyph: "select_window",
                    go: () => t.workspace?.name === Sea.deep ? Verre.later(() => Sea.riseNow(Sea.sunk.find(i => i.window === t))) : Verre.leave('hl.dsp.focus({ window = "address:' + (t.address.startsWith("0x") ? "" : "0x") + t.address + '" })') })
            }
            if (files.q === q) for (const p of files.list) out.push({ s: 15, name: p.replace(/\/$/, "").split("/").pop(), sub: p.replace(Verre.home, "~"), glyph: p.endsWith("/") ? "folder" : "draft", go: () => Verre.launch(["xdg-open", p]) })
            if (q.length > 2) for (const c of pasted.filter(c => c.text.toLowerCase().includes(q)).slice(0, 2)) out.push({ s: 14, name: c.text, sub: "Clipboard", glyph: "content_paste", go: () => { Verre.act(["copy", c.id]); Verre.say("Copied") } })
        }
        // A sentence rather than a name.
        if (Sea.canAsk && field.text.trim().split(/\s+/).length > 2) out.push({ s: out.some(o => o.s >= 40) ? 13 : 45, name: field.text.trim(), sub: "Do this with my windows", glyph: "auto_awesome", go: () => Sea.wish(l.asked) })
        return out.sort((x, y) => y.s - x.s || (y.n || 0) - (x.n || 0) || x.name.localeCompare(y.name)).slice(0, 8)
    }
    property string asked: ""
    function run(item) {
        if (!item) return
        asked = field.text.trim()
        const what = extra > 0 ? item.extras?.[extra - 1] : null
        Verre.stage = ""
        ;(what ?? item).go()
    }

    ListView {
        id: list
        property int at: 0                 // the tile
        anchors { left: parent.left; right: parent.right; top: field.bottom; bottom: parent.bottom; margins: 18; topMargin: 10 }
        model: l.resting ? [] : l.results
        onCurrentIndexChanged: l.extra = 0
        visible: !l.resting
        spacing: 2
        clip: true
        highlightMoveDuration: Verre.ms(220)
        highlight: Rectangle { radius: 18; color: Qt.alpha(Verre.accent, .14); border.color: Qt.alpha(Verre.accent, .35) }
        delegate: MouseArea {
            id: row
            required property var modelData
            required property int index
            width: list.width
            height: 52
            hoverEnabled: true
            onPositionChanged: list.currentIndex = index
            onClicked: l.run(modelData)
            readonly property bool chosen: ListView.isCurrentItem
            Image {
                id: icon
                scale: row.chosen ? 1.14 : 1
                Behavior on scale { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30
                sourceSize: Qt.size(60, 60)
                source: row.modelData.icon ?? ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                // With QSG_TRANSIENT_IMAGES the first screen to draw a cached icon frees it for the other.
                cache: false
            }
            Text { anchors.centerIn: icon; visible: icon.status !== Image.Ready; text: row.modelData.glyph ?? ""; font.family: Verre.icons; font.pixelSize: 26; color: Verre.accent }
            Row {
                id: more
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 6
                Repeater {
                    model: row.chosen ? row.modelData.extras ?? [] : []
                    delegate: Pill { required property var modelData; required property int index; size: 30; text: modelData.name; on: l.extra === index + 1; onClicked: { l.extra = index + 1; l.run(row.modelData) } }
                }
            }
            Column {
                anchors { left: icon.right; leftMargin: 14; right: more.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                Text { width: parent.width; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.PlainText; text: row.modelData.name.replace(/\s+/g, " "); color: Verre.ink; font.family: Verre.face; font.pixelSize: 16 }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    visible: text !== ""
                    textFormat: Text.PlainText
                    text: row.modelData.sub
                    color: Verre.mute; font.family: Verre.face; font.pixelSize: 12
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0 && !l.resting
            text: "No match"
            color: Verre.mute; font.family: Verre.face; font.pixelSize: 15
        }
    }

    Grid {
        id: tiles
        anchors { left: parent.left; right: parent.right; top: field.bottom; margins: 18; topMargin: 14 }
        columns: 4
        visible: l.resting
        Repeater {
            model: l.results
            delegate: MouseArea {
                id: tile
                required property var modelData
                required property int index
                readonly property bool chosen: list.at === index
                width: tiles.width / 4; height: 112
                hoverEnabled: true
                onPositionChanged: list.at = index
                onClicked: l.run(modelData)
                Rectangle { anchors { fill: parent; margins: 4 } radius: 26; color: Qt.alpha(Verre.accent, tile.chosen ? .14 : 0); border.color: Qt.alpha(Verre.accent, tile.chosen ? .35 : 0); Behavior on color { ColorAnimation { duration: Verre.ms(140) } } }
                Item {
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 18 }
                    width: 44; height: 44
                    scale: tile.pressed ? .9 : tile.chosen ? 1.12 : 1
                    Behavior on scale { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                    Image { id: face; anchors.fill: parent; sourceSize: Qt.size(96, 96); source: tile.modelData.icon ?? ""; asynchronous: true; cache: false }
                    Text { anchors.centerIn: parent; visible: face.status !== Image.Ready; text: "apps"; font.family: Verre.icons; font.pixelSize: 38; color: Verre.accent }
                }
                Text { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12; bottomMargin: 16 } horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; textFormat: Text.PlainText; text: tile.modelData.name.replace(/ \(.*\)$/, ""); color: tile.chosen ? Verre.ink : Qt.alpha(Verre.ink, .75); font.family: Verre.face; font.pixelSize: 13 }
            }
        }
    }
    Field {
        id: field
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        hint: Sea.canAsk ? "Find anything, or say what to do" : "App, window, file, sum, action…"
        input.onTextChanged: list.currentIndex = 0
        input.Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) Verre.stage = ""
            else if (l.resting && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Tab, Qt.Key_Backtab].includes(event.key)) {
                const step = { [Qt.Key_Left]: -1, [Qt.Key_Backtab]: -1, [Qt.Key_Right]: 1, [Qt.Key_Tab]: 1, [Qt.Key_Up]: -4, [Qt.Key_Down]: 4 }[event.key], to = list.at + step
                if (to >= 0 && to < l.results.length) list.at = to
            }
            else if (event.key === Qt.Key_Right && field.input.cursorPosition === field.text.length && l.extra < (l.results[list.currentIndex]?.extras?.length ?? 0)) l.extra++
            else if (event.key === Qt.Key_Left && l.extra > 0) l.extra--
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1)
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) list.currentIndex = Math.max(0, list.currentIndex - 1)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) l.run(l.results[l.resting ? list.at : list.currentIndex])
            else return
            event.accepted = true
        }
    }
}
