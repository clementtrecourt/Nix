import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray

// Bottom-right drawer: volume, one slider per app playing, where the sound goes, Bluetooth
// devices, and the icons of background apps with their menus.
Item {
    id: s
    property bool active: false
    anchors.fill: parent
    readonly property real wanted: all.implicitHeight + 44
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.isSink && n.audio)
    readonly property var sinks: Pipewire.nodes.values.filter(n => !n.isStream && n.isSink && n.audio)
    readonly property var devices: Bluetooth.devices.values.filter(d => d.paired)
    // Always bound: a node bound on opening shows 0 until its volume arrives.
    PwObjectTracker { objects: [...s.streams, ...s.sinks] }
    function label(n) { const t = n.properties["application.name"] || n.description || n.nickname || n.name; return t.charAt(0).toUpperCase() + t.slice(1) }

    // Menu of a background app: the stack of opened submenus, empty when closed.
    property var trail: []
    onActiveChanged: trail = []
    QsMenuOpener { id: menu; menu: s.trail[s.trail.length - 1] ?? null }

    Column {
        id: all
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
        spacing: 10
        Repeater {
            model: [s.sink, ...s.streams].filter(n => n)
            delegate: Column {
                id: line
                required property var modelData
                required property int index
                width: all.width; spacing: 2
                Item {
                    width: parent.width; height: 18
                    Text { width: parent.width - 50; elide: Text.ElideRight; text: line.index ? s.label(line.modelData) : "Volume"; textFormat: Text.PlainText; color: Verre.ink; font.family: Verre.face; font.pixelSize: line.index ? 13 : 15 }
                    Text { anchors.right: parent.right; text: Math.round((line.modelData.audio?.volume ?? 0) * 100); color: Verre.accent; font.family: Verre.face; font.pixelSize: 13 }
                }
                Row {
                    width: parent.width; spacing: 10
                    Pill { id: hush; size: 28; icon: line.modelData.audio?.muted ? "volume_off" : "volume_up"; on: !!line.modelData.audio?.muted; onClicked: line.modelData.audio.muted = !line.modelData.audio.muted }
                    Bar {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - hush.width - 10
                        value: line.modelData.audio?.volume ?? 0
                        onMoved: to => { line.modelData.audio.muted = false; line.modelData.audio.volume = to }
                    }
                }
            }
        }
        Head { visible: outs.visible; text: "Output" }
        Flow {
            id: outs
            visible: s.sinks.length > 1
            width: parent.width; spacing: 6
            Repeater {
                model: s.sinks
                delegate: Pill { required property var modelData; text: (modelData.nickname || s.label(modelData)).slice(0, 34); on: modelData === s.sink; onClicked: Pipewire.preferredDefaultAudioSink = modelData }
            }
        }
        Head { visible: blue.visible; text: "Bluetooth" }
        Flow {
            id: blue
            visible: !!Bluetooth.defaultAdapter
            width: parent.width; spacing: 6
            Pill {
                icon: "bluetooth"; on: !!Bluetooth.defaultAdapter?.enabled
                onClicked: Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
            }
            Repeater {
                model: s.devices
                delegate: Pill {
                    required property var modelData
                    text: modelData.name + (modelData.batteryAvailable ? " · " + Math.round(modelData.battery * 100) + " %" : "")
                    on: modelData.connected
                    onClicked: modelData.connected ? modelData.disconnect() : modelData.connect()
                }
            }
        }
        Head { visible: tray.visible; text: "Background apps" }
        Flow {
            id: tray
            visible: SystemTray.items.values.length > 0
            width: parent.width; spacing: 6
            Repeater {
                model: SystemTray.items
                delegate: MouseArea {
                    id: app
                    required property var modelData
                    width: 40; height: 40
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: event => {
                        const showing = s.trail[0] === modelData.menu
                        if (event.button === Qt.MiddleButton) modelData.secondaryActivate()
                        else if (event.button === Qt.RightButton || modelData.onlyMenu) s.trail = showing || !modelData.hasMenu ? [] : [modelData.menu]
                        else { modelData.activate(); Verre.stage = "" }
                    }
                    Rectangle { anchors.fill: parent; radius: 14; color: app.containsMouse ? Qt.alpha(Verre.accent, .18) : Verre.raised }
                    Image { anchors.centerIn: parent; width: 22; height: 22; sourceSize: Qt.size(44, 44); source: app.modelData.icon; asynchronous: true; cache: false }
                }
            }
        }
        Column {
            width: parent.width
            visible: s.trail.length > 0
            Pill { visible: s.trail.length > 1; icon: "arrow_back"; onClicked: s.trail = s.trail.slice(0, -1) }
            Repeater {
                model: menu.children
                delegate: MouseArea {
                    id: entry
                    required property var modelData
                    width: all.width; height: modelData.isSeparator ? 9 : 32
                    enabled: modelData.enabled && !modelData.isSeparator
                    hoverEnabled: true
                    onClicked: {
                        if (modelData.hasChildren) s.trail = [...s.trail, modelData]
                        else { modelData.triggered(); Verre.stage = "" }
                    }
                    Rectangle { anchors.fill: parent; radius: 12; color: Qt.alpha(Verre.accent, entry.containsMouse ? .14 : 0) }
                    Rectangle { visible: entry.modelData.isSeparator; anchors.centerIn: parent; width: parent.width; height: 1; color: Qt.alpha(Verre.ink, .1) }
                    Text {
                        anchors { left: parent.left; right: parent.right; leftMargin: 12; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight; textFormat: Text.PlainText
                        text: (entry.modelData.checkState === Qt.Checked ? "✓ " : "") + entry.modelData.text.replace(/_(?=\S)/, "") + (entry.modelData.hasChildren ? "  ›" : "")
                        color: entry.modelData.enabled ? Verre.ink : Verre.mute; font.family: Verre.face; font.pixelSize: 13
                    }
                }
            }
        }
        Row {
            spacing: 6
            Pill { icon: "tune"; text: "Settings"; onClicked: Verre.open("settings") }
            Pill { icon: "power_settings_new"; text: "Power"; onClicked: Verre.open("power") }
        }
    }
}
