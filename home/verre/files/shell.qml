//@ pragma AppId verre-files
//@ pragma Env QSG_USE_SIMPLE_ANIMATION_DRIVER=1
import QtQuick
import Quickshell
import Quickshell.Io

// Files. A process of its own, so that nothing here can take the shell or the lock down with it.
// It stays when its last window closes: the next one is there at once. open.sh starts and calls it.
ShellRoot {
    id: root
    property var windows: []
    property int count: 0
    function open(path, select) { windows = [...windows, { key: ++count, path: path || Hands.home, select: select || "" }] }
    // Another program wants a file, or a place for one.
    function choose(note) { Hands.ask({ do: "question", note: note }, r => { if (r.ask) windows = [...windows, { key: ++count, path: r.folder, select: r.ask.kind === "open" && r.ask.name ? r.folder + "/" + r.ask.name : "", note: note, ask: r.ask }] }) }
    Component.onCompleted: { const p = Quickshell.env("VERRE_FILES"); if (!p) return; const [what, to, on] = p.split("\n"); what === "choose" ? choose(to) : open(to, on) }
    IpcHandler {
        target: "files"
        function open(path: string, select: string): void { root.open(path, select) }
        function choose(note: string, none: string): void { root.choose(note) }
        function drop(note: string): void { root.windows = root.windows.filter(w => w.note !== note) }
        function status(): string { return "windows=" + root.windows.length + " " + books.instances.map(w => w.told).join(" | ") }
        // Windows first: Qt crashes when it exits with a text field in use.
        function quit(): void { root.windows = []; bye.start() }
        function press(name: string): void { books.instances[books.instances.length - 1]?.order(name) }
    }
    Timer { id: bye; interval: 150; onTriggered: Qt.quit() }
    Variants {
        id: books
        model: root.windows
        delegate: FloatingWindow {
            id: win
            required property var modelData
            readonly property string told: files.told
            function order(name) { files.order(name) }
            title: modelData.ask ? (modelData.ask.title || "Choose") + " — Choose" : files.title + " — Files"
            color: "transparent"
            implicitWidth: 1180; implicitHeight: 760
            minimumSize: Qt.size(420, 320)
            // Comes with everything in it: an empty window would be seen for a moment.
            visible: false
            property bool came: false
            function come() { if (came) return; came = true; visible = true; if (modelData.note) Hands.ask({ do: "shown", note: modelData.note }) }
            Timer { running: true; interval: 250; onTriggered: win.come() }
            onVisibleChanged: if (!visible && came) { files.giveUp(); Qt.callLater(() => root.windows = root.windows.filter(w => w.key !== win.modelData.key)) }
            Files {
                id: files
                key: win.modelData.key
                asking: win.modelData.ask ?? null; note: win.modelData.note ?? ""
                start: win.modelData.path; startOn: win.modelData.select
                onAnother: path => root.open(path)
                onLeave: win.visible = false
                onReady: win.come()
            }
        }
    }
}
