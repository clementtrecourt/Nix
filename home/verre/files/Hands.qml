pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Everything that touches the disk goes through hands.py; here only questions and answers.
Singleton {
    id: h
    readonly property string home: Quickshell.env("HOME")
    property int last: 0
    property var waiting: ({})
    signal peeked(string path)
    signal changed(string path, bool gone)
    signal weighed(string window, string path, string entry, real size, bool whole)
    signal finished(var job)
    property var jobs: ({})              // id -> {label, done, total}
    property var places: []

    // What is asked before the helper runs waits for it.
    property var early: []
    function send(line) { hands.ready ? hands.write(line + "\n") : early.push(line) }
    function ask(what, then) {
        const id = ++last
        if (then) waiting[id] = then
        send(JSON.stringify(Object.assign({ id: id }, what)))
        return id
    }
    // A change on disk; the window hears of it through `finished`.
    function act(name, what, label) { return ask(Object.assign({ do: "act", act: name, label: label ?? "" }, what)) }
    function refreshPlaces() { ask({ do: "places" }, r => { if (r.places) h.places = r.places }) }

    // What tiles show, asked for as they come into view and kept until the file changes.
    property var peeks: ({})
    property var wanted: []
    function peek(item) {
        const known = peeks[item.path]
        if (known && known.time === item.time) return known
        peeks[item.path] = { time: item.time }
        wanted.push(item.path)
        gather.start()
        return known ?? peeks[item.path]
    }
    Timer { id: gather; interval: 20; onTriggered: { h.send(JSON.stringify({ do: "peek", paths: h.wanted })); h.wanted = [] } }

    Process {
        id: hands
        running: true
        stdinEnabled: true
        property bool ready: false
        onStarted: { ready = true; for (const line of h.early) write(line + "\n"); h.early = [] }
        command: ["python3", Quickshell.shellDir + "/hands.py"]
        stdout: SplitParser {
            onRead: line => {
                const m = JSON.parse(line)
                if (m.event === "peek") { h.peeks[m.path] = Object.assign({ time: h.peeks[m.path]?.time }, m); h.peeked(m.path) }
                else if (m.event === "changed") h.changed(m.path, m.gone)
                else if (m.event === "weight") h.weighed(m.window, m.path, m.entry, m.size, m.whole)
                else if (m.event === "job") {
                    const next = Object.assign({}, h.jobs)
                    if (m.over) delete next[m.job]; else next[m.job] = m
                    h.jobs = next
                    if (m.over) h.finished(m)
                } else {
                    const then = h.waiting[m.id]
                    delete h.waiting[m.id]
                    then?.(m)
                }
            }
        }
        onExited: { ready = false; again.start() }
    }
    Timer { id: again; interval: 500; onTriggered: { h.waiting = {}; h.jobs = {}; hands.running = true } }
    Component.onCompleted: refreshPlaces()

    // ---- words
    function weight(n) {
        if (n < 1000) return n + " B"
        const units = ["kB", "MB", "GB", "TB"]
        let i = -1
        do { n /= 1000; i++ } while (n >= 999.5 && i < 3)
        return (n < 10 ? n.toFixed(1) : Math.round(n)) + " " + units[i]
    }
    function when(t) {
        const d = new Date(t * 1000), days = Math.floor((new Date().setHours(24, 0, 0, 0) - d) / 86400000)
        return days < 1 ? Qt.formatTime(d, "HH:mm") : days < 2 ? "Yesterday" : days < 7 ? Qt.locale("en_GB").toString(d, "dddd") : Qt.locale("en_GB").toString(d, d.getFullYear() === new Date().getFullYear() ? "d MMM" : "d MMM yyyy")
    }
    readonly property var glyphs: ({ picture: "image", video: "movie", audio: "music_note", pdf: "picture_as_pdf", archive: "folder_zip", code: "code", text: "notes", sheet: "table", document: "description", slides: "slideshow", font: "font_download", disk: "album", app: "apps", file: "draft", folder: "folder" })
    readonly property var named: ({ Downloads: "download", Documents: "description", Pictures: "image", Videos: "movie", Music: "music_note", Desktop: "desktop_windows", Code: "code", Projects: "code", Games: "stadia_controller", Trash: "delete", ".ssh": "key", ".config": "tune", node_modules: "deployed_code", Wallpapers: "wallpaper", Screenshots: "screenshot_region", Public: "groups", Templates: "contract" })
    function glyph(item) { return item.lost ? "link_off" : item.dir ? named[item.name] ?? (peeks[item.path]?.git ? "account_tree" : "folder") : glyphs[item.kind] ?? "draft" }
    function base(path) { return path === "trash:" ? "Trash" : path === "/" ? "/" : path.split("/").pop() }
    function parent(path) { return path === "/" || path === "trash:" ? "" : path.slice(0, path.lastIndexOf("/")) || "/" }
    function url(path) { return "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F") }
}
