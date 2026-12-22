import QtQuick
import Quickshell

// A file window made like the screen around it: its own black frame, and everything it has to say
// flows out of that frame. Places on the left, the way here at the foot, the search from the top,
// a look at the file from the right, questions from below. The keyboard does all of it.
Item {
    id: w
    required property int key
    property string start: Hands.home
    property string startOn: ""
    signal another(string path)
    signal leave()
    // ---- a file for another program
    property var asking: null            // what portal.py wrote: kind, title, filters, name…
    property string note: ""
    property bool answered: false
    property int filter: asking?.filter ?? 0
    readonly property bool saving: asking?.kind === "save"
    readonly property var globs: asking?.filters?.[filter]?.globs ?? []
    readonly property var sieve: !globs.length || globs.includes("*") ? null : new RegExp("^(" + globs.map(g => g.replace(/[.+^${}()|\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".")).join("|") + ")$", "i")
    function reply(paths) { if (answered || !note) return; answered = true; Hands.ask({ do: "answer", note: note, paths: paths, folder: now.path, filter: filter, kind: asking.kind, free: asking.kind === "files" }); if (paths.length) leave() }
    function giveUp() { reply([]) }
    function accept() {
        const here = now.path, at = name => (here === "/" ? "" : here) + "/" + name
        if (here === "trash:") return
        if (asking.kind === "files") return reply((asking.names ?? []).map(at))
        if (saving) {
            const name = naming.text.trim(), there = now.items.find(i => i.name === name)
            if (!name || name === "." || name === ".." || name.includes("/")) { naming.input.forceActiveFocus(); return }
            if (there?.dir) { visit(there.path); return }
            if (there && !sure.running) { sure.restart(); return }
            return reply([at(name)])
        }
        const some = now.subjects().filter(i => !!i.dir === asking.directory)
        if (asking.directory) return reply(now.count && some.length ? (asking.multiple ? some : some.slice(0, 1)).map(i => i.path) : [here])
        if (some.length) reply((asking.multiple ? some : some.slice(0, 1)).map(i => i.path))
        else if (now.here?.dir) openItem(now.here)
    }
    Timer { id: sure; interval: 5000 }
    signal ready()
    anchors.fill: parent
    readonly property var folders: [one, two]
    property int front: 0
    readonly property var now: folders[front]
    readonly property string title: Hands.base(now.path || start)
    readonly property string told: [now.path, now.mode, now.rows.length + " rows", "at=" + (now.here?.name ?? "-"), "picked=" + now.count, "look=" + looking, "typed=" + typed.text, menu.shown ? "menu=" + menu.rows.length + "@" + Math.round(menu.x) + "," + Math.round(menu.y) + " " + Math.round(menu.width) + "x" + Math.round(menu.height) + " s" + menu.scale.toFixed(2) + " o" + menu.opacity.toFixed(2) : "", notice.open ? "says=" + notice.words : ""].join(" ")
    property bool hidden: false
    property bool looking: false
    property var past: []
    property var ahead: []
    property var leaving: ({})           // cut, waiting to be pasted
    property bool carrying: false

    // ---- going somewhere
    Component.onCompleted: { visit(start, { on: startOn }); if (saving) { naming.text = asking.name; naming.input.forceActiveFocus(); const dot = asking.name.lastIndexOf("."); dot > 0 ? naming.input.select(0, dot) : naming.input.selectAll() } else typed.forceActiveFocus() }
    property int asked: 0
    function visit(path, how) {
        how = how ?? {}
        const mine = ++asked
        Hands.ask({ do: "list", path: path, hidden: hidden }, r => {
            if (mine !== asked) return
            if (r.problem) { say(r.problem, r.problem === "Not allowed" ? "lock" : "error"); ready(); return }
            arrive(r, how)
        })
    }
    function arrive(r, how) {
        const old = now, next = folders[1 - front], first = !old.loaded
        pouring.stop(); settle()
        typed.text = ""
        if (!first && !how.trail) { past = [...past, old.path].slice(-60); ahead = [] }
        next.words = ""; next.picked = ({}); next.marks = ({})
        next.path = r.path; next.mode = r.view || w.usual; next.zoom = old.zoom
        next.sort = r.path === "trash:" ? "time" : old.path === "trash:" ? "name" : old.sort; next.down = false
        next.writable = r.writable; next.free = r.free ?? 0
        const up = !first && old.path.startsWith(r.path === "/" ? "/" : r.path + "/")
        next.held = how.on || (up ? Hands.parent(old.path) === r.path ? old.path : r.path + (r.path === "/" ? "" : "/") + old.path.slice(r.path.length).split("/").filter(x => x)[0] : "")
        next.at = 0; next.items = r.items; next.loaded = true
        next.choose([next.held || next.rows[0]?.path])
        const from = up ? null : how.spot ?? Qt.point(old.width / 2, old.height / 2)
        front = 1 - front
        if (r.path !== "trash:") {
            Hands.ask({ do: "git", path: r.path }, g => { if (next.path === r.path) next.marks = g.marks ?? {} })
            if (!how.on) Hands.ask({ do: "visit", path: r.path })
        }
        if (old.path !== next.path && old.path) Hands.ask({ do: "leave", path: old.path })
        if (first) { old.path = ""; ready(); return }
        w.up = up
        pouring.from = up ? 1 : 0; pouring.to = up ? 0 : 1; open = pouring.from; flowing = true
        // The tile to draw back into exists once the parent is laid out.
        Qt.callLater(() => { centre = up ? next.spot(next.held) ?? Qt.point(next.width / 2, next.height / 2) : from; pouring.start() })
    }
    property string usual: "tiles"
    property bool flowing: false
    property bool up: false
    property real open: 1
    property point centre: Qt.point(0, 0)
    NumberAnimation { id: pouring; target: w; property: "open"; duration: Verre.ms(420); easing.type: Easing.BezierSpline; easing.bezierCurve: w.up ? [.5, 0, .3, 1, 1, 1] : [.25, .3, .2, 1, 1, 1]; onFinished: w.settle() }
    function settle() { flowing = false; const old = folders[1 - front]; if (old.loaded && old !== now) { old.items = []; old.path = ""; old.loaded = false } }
    function refresh(then) {
        const f = now, path = f.path
        Hands.ask({ do: "list", path: path, hidden: hidden }, r => {
            if (f.path !== path || f !== now) return
            if (r.problem) { visit(Hands.parent(path) || Hands.home); return }
            f.items = r.items; f.free = r.free ?? 0
            if (then) f.choose(then)
            if (path !== "trash:") Hands.ask({ do: "git", path: path }, g => { if (f.path === path) f.marks = g.marks ?? {} })
        })
    }
    function rise() { const up = Hands.parent(now.path); if (up) visit(up) }
    function trail(back) {
        const from = back ? past : ahead
        if (!from.length) return
        const to = from[from.length - 1], here = now.path
        if (back) { past = past.slice(0, -1); ahead = [...ahead, here] } else { ahead = ahead.slice(0, -1); past = [...past, here] }
        visit(to, { trail: true })
    }
    Connections {
        target: Hands
        function onChanged(path, gone) { if (path === w.now.path) gone ? w.visit(Hands.parent(path) || Hands.home) : w.refresh() }
        function onFinished(job) {
            if (job.window !== String(w.key)) return
            Hands.refreshPlaces()
            const n = job.made?.length ?? 0, dirs = (job.made ?? []).map(Hands.parent)
            w.refresh(n && dirs[0] === w.now.path ? job.made : undefined)
            if (job.problem) w.say(job.problem, "error", job.act !== "undo")
            else if (job.say) w.say(job.say, "undo")
            else if (job.act === "trash") w.say(w.busyWith + " in the trash", "delete", true)
            else if (job.act === "empty") w.say("The trash is empty", "delete")
            else if (["copy", "move", "paste", "pack", "unpack", "restore"].includes(job.act) && n) w.say((n > 1 ? n + " items" : Hands.base(job.made[0])) + ({ copy: " copied", move: " moved", paste: " here", pack: " made", unpack: " unpacked", restore: " put back" })[job.act], "check", true)
        }
    }

    // ---- doing something
    property string busyWith: ""
    function names(list) { return list.length === 1 ? list[0].name : list.length + " items" }
    function act(name, what, label) { Hands.act(name, Object.assign({ window: String(key) }, what), label) }
    function openItem(item) {
        if (!item) return
        if (now.path === "trash:") { looking = true; return }
        if (asking && !item.dir) { if (saving) { naming.text = item.name; naming.input.forceActiveFocus() } else accept(); return }
        if (item.dir) { const p = now.spot(item.path); visit(item.path, { spot: p }) }
        else { Verre.launch(["xdg-open", item.path], Hands.parent(item.path)); say("Opening " + item.name, "open_in_new") }
    }
    function order(name) {
        const some = now.subjects(), paths = some.map(i => i.path), here = now.path, bin = here === "trash:"
        const one = some.length === 1 ? some[0] : null
        if (asking && (name === "window" || name === "terminal")) return
        if (name === "open") some.length > 1 ? some.filter(i => !i.dir).slice(0, 12).forEach(openItem) : openItem(one)
        else if (name === "window") another(one?.dir ? one.path : bin ? Hands.home : here)
        else if (name === "terminal") Verre.launch(["kitty", "--directory", one?.dir ? one.path : here])
        else if (name === "copy" || name === "cut") { if (!paths.length || bin) return; leaving = name === "cut" ? paths.reduce((all, p) => { all[p] = true; return all }, {}) : ({}); Hands.ask({ do: "clip", paths: paths, cut: name === "cut" }); say(names(some) + (name === "cut" ? " cut" : " copied"), name === "cut" ? "content_cut" : "content_copy") }
        else if (name === "paste") { if (now.writable) act("paste", { into: here }, "Pasting"); leaving = ({}) }
        else if (name === "path") { if (paths.length) { Quickshell.execDetached(["wl-copy", "--", paths.join("\n")]); say("Path copied", "link") } }
        else if (name === "trash") { if (bin || !paths.length) return; busyWith = names(some); act("trash", { paths: paths }) }
        else if (name === "restore") act("restore", { paths: paths })
        else if (name === "empty") { if (emptying.running) { emptying.stop(); act("empty", {}) } else { emptying.restart(); say("This cannot be undone. Once more to empty it", "warning") } }
        else if (name === "undo") act("undo", {})
        else if (name === "rename") { if (one && !bin) question.ask("rename", one.name, one) }
        else if (name === "folder" || name === "file") { if (now.writable) question.ask(name, name === "folder" ? "New folder" : "New file.txt") }
        else if (name === "pack") act("pack", { paths: paths }, "Packing " + names(some))
        else if (name === "unpack") { if (one) act("unpack", { path: one.path }, "Unpacking " + one.name) }
        else if (name === "duplicate") act("copy", { paths: paths, into: here }, "Copying " + names(some))
        else if (name === "pin") { Hands.ask({ do: "keep", pin: one?.dir ? one.path : here }, () => Hands.refreshPlaces()) }
        else if (name === "hidden") { hidden = !hidden; refresh() }
        else if (name === "menu") { const p = now.here ? now.spot(now.here.path) : null; menu.show(now.here, p?.x ?? 60, p?.y ?? 60) }
        else if (name === "accept") { if (asking) accept() }
        else if (name === "look") looking = !looking
        else if (name === "all") now.all()
        else if (name === "up") rise()
        else if (name === "back") trail(true)
        else if (name === "forward") trail(false)
        else if (name.startsWith("view:")) { now.mode = usual = name.slice(5); Hands.ask({ do: "keep", path: here, view: now.mode }) }
        else if (name.startsWith("sort:")) { const by = name.slice(5); if (now.sort === by) now.down = !now.down; else { now.sort = by; now.down = false } }
        else if (name.startsWith("go:")) visit(name.slice(3))
        else if (name.startsWith("type:")) typed.text = name.slice(5)
    }
    Timer { id: emptying; interval: 5000 }
    function say(words, icon, undo) { notice.words = words; notice.icon = icon ?? "info"; notice.undo = !!undo; notice.told = true; hush.interval = undo ? 7000 : 3200; hush.restart() }
    Timer { id: hush; onTriggered: notice.told = false }

    // Dropped: from here it moves on the same disk's terms, from elsewhere it is copied.
    function take(urls, into, copy) {
        const paths = urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, ""))).filter(p => p.startsWith("/"))
        if (!paths.length || into === "trash:" && !paths.length) return
        if (into === "trash:") { busyWith = paths.length === 1 ? Hands.base(paths[0]) : paths.length + " items"; act("trash", { paths: paths }); return }
        const move = carrying && !copy
        act(move ? "move" : "copy", { paths: paths, into: into }, (move ? "Moving " : "Copying ") + (paths.length === 1 ? Hands.base(paths[0]) : paths.length + " items"))
    }
    Item {
        id: parcel
        visible: false
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.proposedAction: Qt.CopyAction
        Drag.onDragFinished: w.carrying = false
    }
    function carry(items) {
        if (!items.length || now.path === "trash:") return
        carrying = true
        parcel.Drag.mimeData = { "text/uri-list": items.map(i => Hands.url(i.path)).join("\r\n") + "\r\n", "text/plain": items.map(i => i.path).join("\n") }
        chip.words = names(items); chip.glyph = Hands.glyph(items[0])
        chip.grabToImage(shot => { parcel.Drag.imageSource = shot.url; parcel.Drag.hotSpot = Qt.point(20, 20); parcel.Drag.active = true })
    }
    Rectangle {
        id: chip
        property string words
        property string glyph
        x: -2000; width: Math.min(260, tag.implicitWidth + 30); height: 42; radius: 21; color: Verre.accent
        Row { id: tag; anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter } spacing: 8
            Text { anchors.verticalCenter: parent.verticalCenter; text: chip.glyph; font.family: Verre.icons; font.pixelSize: 20; color: "#000000" }
            Text { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 200); elide: Text.ElideMiddle; textFormat: Text.PlainText; text: chip.words; font.family: Verre.face; font.pixelSize: 14; color: "#000000" }
        }
    }

    // ---- keyboard: always here, so that typing is searching
    TextInput {
        id: typed
        width: 1; height: 1; opacity: 0
        onTextChanged: { w.now.words = /^[\/~]/.test(text) ? "" : text; elsewhere.at = -1; elsewhere.found = text ? elsewhere.found : []; text ? dig.restart() : dig.stop(); menu.shown = false }
        Keys.onPressed: e => { if (w.pressed(e)) e.accepted = true }
    }
    readonly property bool roaming: elsewhere.at >= 0
    function pressed(e) {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = !!(e.modifiers & Qt.ShiftModifier), alt = e.modifiers & Qt.AltModifier, k = e.key
        if (menu.shown) { if (menu.press(k)) return true; menu.shown = false }
        if (ctrl) {
            const plain = { [Qt.Key_C]: shift ? "path" : "copy", [Qt.Key_X]: "cut", [Qt.Key_V]: "paste", [Qt.Key_Z]: "undo", [Qt.Key_A]: "all", [Qt.Key_N]: shift ? "folder" : "window", [Qt.Key_H]: "hidden", [Qt.Key_T]: "terminal", [Qt.Key_D]: "duplicate", [Qt.Key_P]: "pin", [Qt.Key_1]: "view:tiles", [Qt.Key_2]: "view:list", [Qt.Key_3]: "view:weight" }[k]
            if (asking && (k === Qt.Key_Return || k === Qt.Key_Enter)) { accept(); return true }
            if (plain) { if (plain !== "window") order(plain); else if (!asking) another(now.path); return true }
            if (k === Qt.Key_W) { leave(); return true }
            if (k === Qt.Key_L) { typed.text = now.path === "trash:" ? "~/" : now.path === "/" ? "/" : now.path.replace(Hands.home, "~") + "/"; return true }
            if (k === Qt.Key_Plus || k === Qt.Key_Equal || k === Qt.Key_Minus) { now.zoom = Math.max(.6, Math.min(2.4, now.zoom * (k === Qt.Key_Minus ? 1 / 1.15 : 1.15))); return true }
            if (k === Qt.Key_0) { now.zoom = 1; return true }
        }
        if (alt && k === Qt.Key_Left) order("back")
        else if (alt && k === Qt.Key_Right) order("forward")
        else if (alt && k === Qt.Key_Up) rise()
        else if (k === Qt.Key_Tab && typed.text && elsewhere.count) elsewhere.at = roaming ? -1 : 0
        else if (roaming && (k === Qt.Key_Down || k === Qt.Key_Up)) { const to = elsewhere.at + (k === Qt.Key_Down ? 1 : -1); elsewhere.at = to < 0 && now.rows.length && !elsewhere.pathlike ? -1 : Math.max(0, Math.min(elsewhere.count - 1, to)) }
        else if (k === Qt.Key_Left && !ctrl) now.step(-1, 0, shift)
        else if (k === Qt.Key_Right && !ctrl) now.step(1, 0, shift)
        else if (k === Qt.Key_Down) now.step(0, 1, shift)
        else if (k === Qt.Key_Up) now.step(0, -1, shift)
        else if (k === Qt.Key_PageDown) now.go(now.at + now.page, shift)
        else if (k === Qt.Key_PageUp) now.go(now.at - now.page, shift)
        else if (k === Qt.Key_Home) now.go(0, shift)
        else if (k === Qt.Key_End) now.go(now.rows.length - 1, shift)
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) enter()
        else if (k === Qt.Key_Escape) { if (typed.text) typed.text = ""; else if (now.count) now.picked = ({}); else if (looking) looking = false; else if (asking) leave(); else notice.told = false }
        else if (k === Qt.Key_Backspace && !typed.text) rise()
        else if (k === Qt.Key_Space && !typed.text) order("look")
        else if (k === Qt.Key_Delete) now.path === "trash:" ? say("Emptied from its menu, all of it at once", "delete") : order("trash")
        else if (k === Qt.Key_F2) order("rename")
        else if (k === Qt.Key_F5) refresh()
        else if (k === Qt.Key_F1) help.shown = !help.shown
        else if (k === Qt.Key_Menu || (k === Qt.Key_F10 && shift)) order("menu")
        else return false
        return true
    }
    function enter() {
        if (roaming || typed.text && (elsewhere.pathlike || !now.rows.length)) {
            const it = elsewhere.found[Math.max(0, elsewhere.at)]
            if (it) it.dir ? visit(it.path) : visit(Hands.parent(it.path), { on: it.path })
            else if (elsewhere.pathlike) visit(typed.text.replace(/(.)\/+$/, "$1"))
        } else now.count > 1 ? order("open") : openItem(now.here)
    }

    // ---- the glass
    readonly property int rail: 56
    readonly property int foot: asking ? 104 : 44
    Item {
        id: stage
        x: w.rail - Verre.frame; width: parent.width - x; height: parent.height - w.foot + Verre.frame
        Rectangle { anchors { fill: parent; margins: Verre.frame - 2 } radius: 26; color: Qt.alpha(Verre.surface, .74) }
        Item {
            id: pane
            anchors { fill: parent; margins: Verre.frame; rightMargin: Verre.frame + (stage.width > 780 ? look.out : 0) }
            clip: true
            component Side: Folder {
                id: side
                anchors.fill: parent
                window: w; windowKey: String(w.key)
                sieve: w.sieve; dirsOnly: !!w.asking?.directory
                active: w.now === side
                enabled: active
                visible: loaded && (active || w.flowing)
                z: active !== w.up ? 1 : 0
                onOpened: item => w.openItem(item)
                onAsked: (item, x, y) => { typed.forceActiveFocus(); menu.show(item, x, y) }
                onDropped: (urls, into, copy) => w.take(urls, into, copy)
                layer.enabled: w.flowing
                layer.effect: ShaderEffect {
                    property color accent: Verre.accent
                    property size full: Qt.size(width, height)
                    property point centre: w.centre
                    property real open: w.open
                    property real reach: Math.hypot(Math.max(centre.x, width - centre.x), Math.max(centre.y, height - centre.y))
                    property real inner: side.active !== w.up ? 1 : 0
                    fragmentShader: Qt.resolvedUrl("shaders/pour.frag.qsb")
                }
            }
            Side { id: one }
            Side { id: two }
        }
        Blob {
            edge: Verre.frame; radius: 26
            drawers: [look, finder, question, notice]
            readonly property var job: Object.values(Hands.jobs)[0] ?? null
            line: job ? 1 : 0
            Behavior on line { NumberAnimation { duration: 260 } }
            progress: job && job.total ? job.done / job.total : 0
        }

        Drawer {
            id: look
            edge: "right"; depth: 366; length: stage.height + 120; round: 34
            open: w.looking && !!w.now.here
            Look {
                anchors { fill: parent; topMargin: 60; bottomMargin: 60 }
                active: look.open; item: w.now.here; more: Math.max(0, w.now.count - 1)
                weight: w.now.count ? w.now.subjects().reduce((t, i) => t + (i.dir ? 0 : i.size), 0) : 0
                onOrder: name => w.order(name)
            }
        }

        // What is typed, and what goes by that name elsewhere.
        Drawer {
            id: finder
            edge: "top"; length: Math.min(600, stage.width - 60)
            depth: 66 + (elsewhere.count ? 10 + Math.min(7, elsewhere.count) * 46 + 12 : 0)
            Behavior on depth { NumberAnimation { duration: Verre.ms(260); easing.type: Easing.OutCubic } }
            open: typed.text !== ""
            Text { id: lens; x: 24; y: 20; text: elsewhere.pathlike ? "route" : "search"; font.family: Verre.icons; font.pixelSize: 23; color: Verre.accent }
            Text { id: echo; x: 60; y: 20; height: 26; verticalAlignment: Text.AlignVCenter; width: Math.min(implicitWidth, parent.width - 190); elide: Text.ElideLeft; textFormat: Text.PlainText; text: typed.text; color: Verre.ink; font.family: Verre.face; font.pixelSize: 18 }
            Rectangle { x: echo.x + echo.width + 2; y: 22; width: 2; height: 22; color: Verre.accent; SequentialAnimation on opacity { running: finder.open; loops: Animation.Infinite; PauseAnimation { duration: 500 } NumberAnimation { to: 0; duration: 80 } PauseAnimation { duration: 400 } NumberAnimation { to: 1; duration: 80 } } }
            Text { anchors { right: parent.right; rightMargin: 24 } y: 25; text: elsewhere.pathlike ? "" : w.now.rows.length + " here"; color: Verre.mute; font.family: Verre.face; font.pixelSize: 13 }
            Column {
                x: 12; y: 70; width: parent.width - 24
                Repeater {
                    id: elsewhere
                    property var found: []
                    property int at: -1
                    readonly property bool pathlike: /^[\/~]/.test(typed.text)
                    model: Math.min(7, found.length)
                    delegate: MouseArea {
                        id: hit
                        required property int index
                        readonly property var it: elsewhere.found[index]
                        readonly property bool on: elsewhere.at === index || (elsewhere.at < 0 && index === 0 && (elsewhere.pathlike || !w.now.rows.length))
                        width: parent.width; height: 46; hoverEnabled: true
                        onPositionChanged: elsewhere.at = index
                        onClicked: { elsewhere.at = index; w.enter() }
                        Rectangle { anchors { fill: parent; margins: 1 } radius: 16; color: hit.on ? Qt.alpha(Verre.accent, .16) : "transparent" }
                        Tile { x: 8; y: 5; width: 44; height: 36; item: hit.it ?? null; glyphSize: 18 }
                        Text { id: hitName; x: 62; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, parent.width * .5); elide: Text.ElideMiddle; textFormat: Text.PlainText; text: hit.it?.name ?? ""; color: Verre.ink; font.family: Verre.face; font.pixelSize: 15 }
                        Text { anchors { left: hitName.right; leftMargin: 12; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft; textFormat: Text.PlainText; visible: !elsewhere.pathlike; text: Hands.parent(hit.it?.path ?? "/").replace(Hands.home, "~"); color: Verre.mute; font.family: Verre.face; font.pixelSize: 12 }
                    }
                }
            }
        }
        Timer { id: dig; interval: 110; onTriggered: Hands.ask({ do: "search", window: String(w.key), root: w.now.path, words: typed.text, hidden: w.hidden }, r => {
            if (r.old || !typed.text) return
            const shown = new Set(w.now.rows.map(i => i.path))
            elsewhere.found = (r.items ?? []).filter(i => elsewhere.pathlike || !shown.has(i.path))
        }) }

        // Rename and new things.
        QtObject { id: below; property var current: null; property var pulled: null }
        Drawer {
            id: question
            edge: "bottom"; host: below; length: Math.min(520, stage.width - 60); depth: 104
            property string about: ""
            property var item: null
            function ask(what, text, of) {
                about = what; item = of ?? null; answer.text = text; open = true
                answer.input.forceActiveFocus()
                const dot = text.lastIndexOf(".")
                dot > 0 && !of?.dir && what !== "folder" ? answer.input.select(0, dot) : answer.input.selectAll()
            }
            function done(yes) {
                const name = answer.text.trim()
                open = false; typed.forceActiveFocus()
                if (yes && name) about === "rename" ? w.act("rename", { path: item.path, name: name }) : w.act(about, { into: w.now.path, name: name })
            }
            Text { x: 26; y: 14; text: ({ rename: "New name", folder: "Name of the folder", file: "Name of the file" })[question.about] ?? ""; color: Verre.mute; font.family: Verre.face; font.pixelSize: 13 }
            Field {
                id: answer
                x: 20; y: 38; width: parent.width - 40; icon: question.about === "rename" ? "edit" : question.about === "folder" ? "create_new_folder" : "note_add"
                input.Keys.onPressed: e => { if (e.key === Qt.Key_Escape) question.done(false); else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) question.done(true); else return; e.accepted = true }
            }
        }
        Drawer {
            id: notice
            edge: "bottom"; host: below; depth: 60; round: 26
            length: Math.min(stage.width - 60, line.implicitWidth + 48)
            property string words: ""
            property string icon: "info"
            property bool undo: false
            property bool told: false
            open: told && !question.open
            Row {
                id: line
                x: 24; anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                Text { anchors.verticalCenter: parent.verticalCenter; text: notice.icon; font.family: Verre.icons; font.pixelSize: 21; color: Verre.accent }
                Text { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, stage.width - 260); elide: Text.ElideMiddle; textFormat: Text.PlainText; text: notice.words; color: Verre.ink; font.family: Verre.face; font.pixelSize: 15 }
                Pill { anchors.verticalCenter: parent.verticalCenter; visible: notice.undo; size: 36; icon: "undo"; text: "Undo"; onClicked: { notice.told = false; w.order("undo") } }
            }
        }

        // ---- right button
        MouseArea { anchors.fill: parent; enabled: menu.shown || help.shown; acceptedButtons: Qt.AllButtons; onPressed: { menu.shown = false; help.shown = false } }
        Rectangle {
            id: menu
            property bool shown: false
            property var item: null
            property int at: -1
            property real px: 0
            property real py: 0
            readonly property bool packed: item?.kind === "archive" && /\.(zip|tar|tgz|tar\.\w+|tbz2|txz)$/i.test(item.name)
            readonly property var rows: !shown && !fading.running ? [] : w.now.path === "trash:" ? [
                ...(item ? [["undo", "Put back", "restore", ""]] : []), ["delete_forever", emptying.running ? "Press again to empty" : "Empty the trash", "empty", ""]
            ] : item ? [
                ["open_in_new", "Open", "open", "↵"], ...(item.dir ? [["tab", "Open in a new window", "window", ""]] : []), ...(packed ? [["unarchive", "Unpack here", "unpack", ""]] : []),
                [], ["content_cut", "Cut", "cut", "Ctrl X"], ["content_copy", "Copy", "copy", "Ctrl C"], ["link", "Copy the path", "path", "Ctrl ⇧ C"], ["file_copy", "Duplicate", "duplicate", "Ctrl D"],
                [], ["edit", "Rename", "rename", "F2"], ["folder_zip", "Pack into a zip", "pack", ""], ...(item.dir ? [["keep", "Keep on the left", "pin", "Ctrl P"]] : []), ["terminal", "Terminal here", "terminal", "Ctrl T"],
                [], ["delete", "Trash", "trash", "Del"]
            ] : [
                ["create_new_folder", "New folder", "folder", "Ctrl ⇧ N"], ["note_add", "New file", "file", ""], ["content_paste", "Paste", "paste", "Ctrl V"], ["terminal", "Terminal here", "terminal", "Ctrl T"],
                [], ["sort_by_alpha", "Sort by name", "sort:name", ""], ["schedule", "Sort by date", "sort:time", ""], ["straighten", "Sort by size", "sort:size", ""], ["category", "Sort by kind", "sort:kind", ""],
                [], [w.hidden ? "visibility_off" : "visibility", w.hidden ? "Hide hidden files" : "Show hidden files", "hidden", "Ctrl H"], ["keep", "Keep on the left", "pin", "Ctrl P"]
            ]
            function show(of, x, y) { item = of; at = -1; px = x + pane.x; py = y + pane.y; shown = true }
            function press(k) {
                if (k === Qt.Key_Escape) shown = false
                else if (k === Qt.Key_Down || k === Qt.Key_Up) { let i = at; do i = (i + (k === Qt.Key_Down ? 1 : -1) + rows.length) % rows.length; while (!rows[i].length); at = i }
                else if (k === Qt.Key_Return || k === Qt.Key_Enter) { if (at >= 0) run(at) }
                else return false
                return true
            }
            function run(i) { const what = rows[i][2]; if (!(what === "empty" && !emptying.running)) shown = false; w.order(what) }
            Behavior on scale { NumberAnimation { id: fading; duration: Verre.ms(menu.shown ? 260 : 120); easing.type: Easing.BezierSpline; easing.bezierCurve: menu.shown ? Verre.spatial : Verre.accel } }
            scale: shown ? 1 : .2; opacity: Math.max(0, Math.min(1, scale * 1.6 - .5)); visible: opacity > 0
            // Grows from the pointer, whichever way there is room.
            readonly property bool left_: px + width > stage.width - 20
            readonly property bool above: py + height > stage.height - 20
            transformOrigin: left_ ? (above ? Item.BottomRight : Item.TopRight) : (above ? Item.BottomLeft : Item.TopLeft)
            x: left_ ? Math.max(14, px - width) : px; y: above ? Math.max(14, Math.min(py - height, stage.height - height - 14)) : py
            width: 264; height: list.height + 16; radius: 24
            color: Verre.surface; border { width: 1; color: Qt.alpha(Verre.accent, .45) }
            Column {
                id: list
                x: 8; y: 8; width: parent.width - 16
                Repeater {
                    model: menu.rows
                    delegate: MouseArea {
                        id: entry
                        required property int index
                        required property var modelData
                        readonly property bool gap: !modelData.length
                        width: list.width; height: gap ? 9 : 34; enabled: !gap; hoverEnabled: true
                        onPositionChanged: menu.at = index
                        onClicked: menu.run(index)
                        Rectangle { visible: entry.gap; anchors.centerIn: parent; width: parent.width - 24; height: 1; color: Qt.alpha(Verre.accent, .16) }
                        Rectangle { anchors.fill: parent; radius: 16; visible: menu.at === entry.index; color: Qt.alpha(Verre.accent, .18) }
                        Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: entry.modelData[0] ?? ""; font.family: Verre.icons; font.pixelSize: 18; color: Verre.accent }
                        Text { x: 42; anchors.verticalCenter: parent.verticalCenter; text: entry.modelData[1] ?? ""; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
                        Text { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } text: entry.modelData[3] ?? ""; color: Verre.mute; font.family: Verre.face; font.pixelSize: 11 }
                    }
                }
            }
        }
        Rectangle {
            id: help
            property bool shown: false
            anchors.centerIn: parent
            width: Math.min(720, stage.width - 40); height: keys.implicitHeight + 56; radius: 34
            color: Verre.surface; border { width: 1; color: Qt.alpha(Verre.accent, .45) }
            scale: shown ? 1 : .85; opacity: shown ? 1 : 0; visible: opacity > 0
            Behavior on scale { NumberAnimation { duration: Verre.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
            Behavior on opacity { NumberAnimation { duration: Verre.ms(160) } }
            Grid {
                id: keys
                x: 32; y: 28; columns: help.width > 600 ? 2 : 1; columnSpacing: 30; rowSpacing: 9
                Repeater {
                    model: [["Just type", "Find here, then everywhere"], ["/  or  ~", "Go to a path"], ["Tab", "Into what is elsewhere"], ["Enter", "Open"], ["Backspace", "Up one folder"], ["Alt ← →", "Back, forward"], ["Space", "Look at it"], ["Ctrl 1 2 3", "Tiles, list, weight"],
                            ["Ctrl C X V", "Copy, cut, paste"], ["Ctrl Z", "Undo anything"], ["F2", "Rename"], ["Del", "Trash"], ["Ctrl ⇧ N", "New folder"], ["Ctrl N  Ctrl W", "New window, close"], ["Ctrl H", "Hidden files"], ["Ctrl T", "Terminal here"], ["Ctrl P", "Keep on the left"], ["Ctrl + −", "Larger, smaller"]]
                    delegate: Row {
                        required property var modelData
                        spacing: 12; width: (help.width - 64 - (keys.columns - 1) * 30) / keys.columns
                        Text { width: 112; text: modelData[0]; color: Verre.accent; font.family: Verre.face; font.pixelSize: 13 }
                        Text { text: modelData[1]; color: Verre.ink; font.family: Verre.face; font.pixelSize: 13 }
                    }
                }
            }
        }
    }

    // ---- left: places
    Rectangle { width: w.rail - Verre.frame + 1; height: parent.height; color: Verre.surface }
    Rectangle { y: parent.height - w.foot + Verre.frame - 1; width: parent.width; height: w.foot - Verre.frame + 1; color: Verre.surface }
    Column {
        x: 8; y: 12; spacing: 6
        Repeater {
            model: Hands.places
            delegate: MouseArea {
                id: place
                required property var modelData
                readonly property bool here: modelData.path !== "" && w.now.path === modelData.path
                width: 40; height: 40; hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onClicked: e => {
                    if (e.button === Qt.RightButton) { if (modelData.pin) Hands.ask({ do: "keep", pin: modelData.path }, () => Hands.refreshPlaces()); else if (modelData.device && modelData.path) Hands.ask({ do: "unmount", device: modelData.device }, r => { w.say(r.problem ?? r.say, "usb"); Hands.refreshPlaces() }); return }
                    if (e.button === Qt.MiddleButton) { if (modelData.path) w.another(modelData.path); return }
                    if (modelData.path) w.visit(modelData.path, { spot: Qt.point(0, y + 20) })
                    else Hands.ask({ do: "mount", device: modelData.device }, r => { Hands.refreshPlaces(); r.path ? w.visit(r.path, { spot: Qt.point(0, place.y + 20) }) : w.say(r.problem, "usb") })
                    typed.forceActiveFocus()
                }
                Rectangle { anchors.fill: parent; radius: 20; color: catcher.containsDrag ? Qt.alpha(Verre.accent, .4) : place.here ? Verre.accent : place.containsMouse ? Qt.alpha(Verre.accent, .18) : "transparent"; Behavior on color { ColorAnimation { duration: Verre.ms(160) } } }
                Text { anchors.centerIn: parent; text: place.modelData.icon; font.family: Verre.icons; font.pixelSize: 21; color: place.here ? "#000000" : place.modelData.path ? Verre.accent : Verre.mute }
                Rectangle { visible: place.modelData.path === "trash:" && place.modelData.count > 0 && !place.here; x: 27; y: 7; width: 7; height: 7; radius: 4; color: Verre.accent }
                DropArea { id: catcher; anchors.fill: parent; enabled: place.modelData.path !== ""; keys: ["text/uri-list"]; onDropped: drop => { w.take(drop.urls, place.modelData.path, drop.proposedAction === Qt.CopyAction && !w.carrying); drop.accept() } }
                Rectangle {
                    // Its name comes out over the glass.
                    z: 5; x: 46; anchors.verticalCenter: parent.verticalCenter
                    width: told.implicitWidth + 26; height: 34; radius: 17; color: Verre.surface; border { width: 1; color: Qt.alpha(Verre.accent, .4) }
                    transformOrigin: Item.Left; scale: place.containsMouse || catcher.containsDrag ? 1 : .4; opacity: place.containsMouse || catcher.containsDrag ? 1 : 0
                    visible: opacity > 0
                    Behavior on scale { NumberAnimation { duration: Verre.ms(240); easing.type: Easing.OutBack } }
                    Behavior on opacity { NumberAnimation { duration: Verre.ms(110) } }
                    Text { id: told; anchors.centerIn: parent; text: place.modelData.name + (place.modelData.count ? "  ·  " + place.modelData.count : ""); textFormat: Text.PlainText; color: Verre.ink; font.family: Verre.face; font.pixelSize: 14 }
                }
            }
        }
    }

    // ---- foot: the way here, how much, how it is shown
    readonly property var way: {
        const p = now.path || start
        if (p === "trash:") return [{ name: "Trash", path: p }]
        const home = p === Hands.home || p.startsWith(Hands.home + "/"), top = home ? Hands.home : ""
        const out = [home ? { name: "Home", path: Hands.home } : { name: "This computer", path: "/" }]
        let at = top
        for (const part of p.slice(top.length).split("/").filter(x => x)) { at += "/" + part; out.push({ name: part, path: at }) }
        return out
    }
    Row {
        id: path
        x: w.rail + 4; y: parent.height - w.foot + 8; height: 28; spacing: 2
        readonly property int most: Math.max(1, Math.floor((w.width - w.rail - 330) / 120))
        readonly property var shown: w.way.length > most ? [{ name: "…", path: w.way[w.way.length - most - 1].path }, ...w.way.slice(-most)] : w.way
        Repeater {
            model: path.shown
            delegate: MouseArea {
                id: step
                required property var modelData
                required property int index
                readonly property bool last: index === path.shown.length - 1
                width: Math.min(190, stepName.implicitWidth + 26); height: 28; hoverEnabled: true
                onClicked: if (!last) w.visit(modelData.path)
                Rectangle { anchors.fill: parent; radius: 14; color: stepDrop.containsDrag ? Qt.alpha(Verre.accent, .4) : step.last ? Qt.alpha(Verre.accent, .20) : step.containsMouse ? Qt.alpha(Verre.accent, .14) : "transparent"; Behavior on color { ColorAnimation { duration: Verre.ms(140) } } }
                Text { id: stepName; anchors.centerIn: parent; width: Math.min(implicitWidth, step.width - 20); elide: Text.ElideMiddle; textFormat: Text.PlainText; text: step.modelData.name; color: step.last ? Verre.ink : Qt.alpha(Verre.ink, .62); font.family: Verre.face; font.pixelSize: 13 }
                DropArea { id: stepDrop; anchors.fill: parent; keys: ["text/uri-list"]; enabled: !step.last; onDropped: drop => { w.take(drop.urls, step.modelData.path, drop.proposedAction === Qt.CopyAction && !w.carrying); drop.accept() } }
            }
        }
    }
    Row {
        anchors { right: parent.right; rightMargin: 14 }
        y: parent.height - w.foot + 6; height: 32; spacing: 6
        readonly property var job: Object.values(Hands.jobs)[0] ?? null
        Text {
            anchors.verticalCenter: parent.verticalCenter; rightPadding: 8
            text: parent.job && parent.job.label ? parent.job.label + (parent.job.total ? "  ·  " + Math.round(100 * parent.job.done / parent.job.total) + " %" : "")
                : w.now.count ? w.now.count + " chosen" + (w.now.subjects().some(i => !i.dir) ? "  ·  " + Hands.weight(w.now.subjects().reduce((t, i) => t + (i.dir ? 0 : i.size), 0)) : "")
                : w.now.rows.length + (w.now.rows.length === 1 ? " item" : " items") + (w.now.free && w.width > 760 ? "  ·  " + Hands.weight(w.now.free) + " free" : "")
            textFormat: Text.PlainText; color: Verre.mute; font.family: Verre.face; font.pixelSize: 13
        }
        Pill { visible: !!parent.job; size: 32; icon: "close"; onClicked: Hands.ask({ do: "stop", job: parent.job.job }) }
        Repeater {
            model: [["grid_view", "tiles"], ["view_list", "list"], ["bubble_chart", "weight"]]
            delegate: Pill { required property var modelData; size: 32; icon: modelData[0]; on: w.now.mode === modelData[1]; onClicked: { w.order("view:" + modelData[1]); typed.forceActiveFocus() } }
        }
        Pill { size: 32; icon: "visibility"; on: w.looking; onClicked: { w.order("look"); typed.forceActiveFocus() } }
    }

    // ---- foot, when another program waits for an answer
    Item {
        visible: !!w.asking
        x: w.rail; width: parent.width - x - 14; y: parent.height - 56; height: 46
        Row {
            id: answers
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Pill { size: 44; text: "Cancel"; onClicked: w.leave() }
            Pill {
                size: 44; on: true
                readonly property var one: w.now.here
                enabled: !w.asking || w.saving ? naming.text.trim() !== "" : w.asking.kind === "files" || w.asking.directory || (!!one && w.now.rows.length > 0)
                icon: sure.running ? "warning" : w.saving || w.asking?.kind === "files" ? "save" : w.asking?.directory ? "folder_open" : "check"
                text: !w.asking ? "" : sure.running ? "Replace it?" : w.asking.accept || (w.saving ? "Save" : w.asking.kind === "files" ? "Save here" : w.asking.directory ? (w.now.count ? "Choose" : "Choose " + Hands.base(w.now.path)) : w.now.count > 1 && w.asking.multiple ? "Open " + w.now.count : "Open")
                onClicked: w.accept()
            }
        }
        Row {
            id: sorts
            anchors { right: answers.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 6
            readonly property var some: w.asking?.filters ?? []
            Pill {
                visible: parent.some.length > 1; size: 36; icon: "filter_list"
                text: { const n = parent.some[w.filter]?.name ?? ""; return n.length > 24 ? n.slice(0, 23) + "…" : n }
                onClicked: w.filter = (w.filter + 1) % parent.some.length
            }
        }
        Field {
            id: naming
            visible: w.saving
            anchors { left: parent.left; right: sorts.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            icon: "edit"; hint: "Name"
            input.onTextChanged: sure.stop()
            input.Keys.onPressed: e => {
                if (menu.shown || question.open) return
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) w.accept()
                else if (e.key === Qt.Key_Escape) w.leave()
                else if (e.key === Qt.Key_Down || e.key === Qt.Key_Up || e.key === Qt.Key_Tab) { typed.forceActiveFocus(); if (e.key !== Qt.Key_Tab) w.pressed(e) }
                else return
                e.accepted = true
            }
        }
        Text {
            visible: !w.saving
            anchors { left: parent.left; leftMargin: 6; right: sorts.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight; textFormat: Text.PlainText
            text: w.asking?.title || (w.asking?.directory ? "Choose a folder" : "Choose a file")
            color: Verre.ink; font.family: Verre.face; font.pixelSize: 16; font.weight: Font.Medium
        }
    }
}
