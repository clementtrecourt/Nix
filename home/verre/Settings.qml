import QtQuick

// Right drawer. Every change is live and saved to ~/.config/verre/settings.json.
Item {
    id: s
    property bool active: false
    anchors.fill: parent
    onActiveChanged: if (active) forceActiveFocus()
    Keys.onEscapePressed: Verre.stage = ""

    readonly property var faces: ["Google Sans Flex", "Inter", "SF Pro Rounded", "Rubik"].filter(f => Qt.fontFamilies().includes(f))
    readonly property var look: [
        { key: "edge", name: "Frame", low: 0, high: 24, step: 1, unit: " px" },
        { key: "radius", name: "Corners", low: 16, high: 120, step: 1, unit: " px" },
        { key: "size", name: "Size", low: .8, high: 1.4, step: .05, unit: " %", scale: 100 },
        { key: "inset", name: "Corner inset", low: 0, high: 24, step: 1, unit: " px" },
        { key: "accentLightness", name: "Accent lightness", low: .4, high: .95, step: .01, unit: " %", scale: 100 },
        { key: "gleam", name: "Glass edge", low: 0, high: 1, step: .05, unit: " %", scale: 100 }
    ]
    readonly property var pace: [{ key: "speed", name: "Animation speed", low: .5, high: 2, step: .05, unit: "×" }]
    readonly property var night: [
        { key: "nightTemp", name: "Warmth", low: 2500, high: 6000, step: 100, unit: " K" },
        ...(Verre.cfg.nightMode === "auto" ? [{ key: "nightFrom", name: "From", low: 0, high: 23, step: 1, unit: " h" }, { key: "nightTo", name: "Until", low: 0, high: 23, step: 1, unit: " h" }] : [])
    ]

    readonly property real wanted: all.implicitHeight + 52
    Column {
        id: all
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 26 }
        spacing: 14
        Row {
            spacing: 10
            Text { text: "tune"; font.family: Verre.icons; font.pixelSize: 24; color: Verre.accent }
            Text { text: "Verre"; font.family: Verre.face; font.pixelSize: 20; color: Verre.ink; anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            id: modes
            width: parent.width; spacing: 8
            Repeater {
                model: Verre.modes
                delegate: MouseArea {
                    id: tile
                    required property var modelData
                    readonly property bool on: Verre.mode === modelData.key
                    width: (modes.width - 24) / 4; height: 72
                    hoverEnabled: true
                    onClicked: Verre.setMode(modelData.key)
                    Rectangle {
                        anchors.fill: parent; radius: tile.on ? 30 : 20
                        color: tile.on ? Verre.accent : tile.containsMouse ? Qt.alpha(Verre.accent, .18) : Verre.raised
                        Behavior on radius { NumberAnimation { duration: Verre.ms(360); easing.type: Easing.BezierSpline; easing.bezierCurve: Verre.spatial } }
                        Behavior on color { ColorAnimation { duration: Verre.ms(180) } }
                    }
                    Column {
                        anchors.centerIn: parent; spacing: 4
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: tile.modelData.icon; font.family: Verre.icons; font.pixelSize: 24; color: tile.on ? Verre.surface : Verre.accent }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: tile.modelData.name; font.family: Verre.face; font.pixelSize: 12; color: tile.on ? Verre.surface : Verre.ink }
                    }
                }
            }
        }
        Head { text: "Look" }
        Sliders { width: parent.width; model: s.look }
        Flow {
            width: parent.width; spacing: 8
            Repeater {
                model: s.faces
                delegate: MouseArea {
                    required property string modelData
                    readonly property bool on: Verre.cfg.face === modelData
                    width: chip.implicitWidth + 26; height: 34
                    onClicked: Verre.cfg.face = modelData
                    Rectangle { anchors.fill: parent; radius: 17; color: parent.on ? Verre.accent : Verre.raised }
                    Text { id: chip; anchors.centerIn: parent; text: parent.modelData; font.family: parent.modelData; font.pixelSize: 14; color: parent.on ? Verre.surface : Verre.ink }
                }
            }
        }
        Head { text: "Motion" }
        Sliders { width: parent.width; model: s.pace }
        Switches { width: parent.width; model: [{ key: "pour", icon: "water_drop", name: "Windows pour out" }, { key: "wobble", icon: "gesture", name: "Windows bend" }, { key: "physics", icon: "waves", name: "Waves" }, { key: "bead", icon: "touch_app", name: "Bead" }, { key: "wave", icon: "graphic_eq", name: "Music wave" }] }
        Pill { icon: Verre.audible ? "volume_up" : "volume_off"; text: "Sounds"; on: Verre.audible; onClicked: { Verre.cfg.sounds = Verre.audible ? "off" : "on"; Verre.sound("open") } }
        Head { text: "Night light" }
        Row {
            spacing: 8
            Repeater {
                model: [{ key: "auto", name: "By the hour" }, { key: "on", name: "Always" }, { key: "off", name: "Never" }]
                delegate: Pill { required property var modelData; text: modelData.name; on: Verre.cfg.nightMode === modelData.key; onClicked: Verre.cfg.nightMode = modelData.key }
            }
        }
        Sliders { width: parent.width; visible: Verre.cfg.nightMode !== "off"; model: s.night }
        Head { text: "On the frame" }
        Switches { width: parent.width; model: [{ key: "agents", icon: "forum", name: "Agents" }, { key: "rain", icon: "rainy", name: "Rain" }, { key: "history", icon: "history", name: "Remember the day" }, { key: "inbox", icon: "move_to_inbox", name: "Receive files" }, { key: "lyrics", icon: "lyrics", name: "Lyrics" }, { key: "guide", icon: "stadia_controller", name: "PS button" }] }
        Row {
            spacing: 8
            Pill { icon: "wallpaper"; text: "Wallpapers"; onClicked: Verre.open("walls") }
            Pill { icon: "lock"; text: "Lock"; onClicked: { Verre.stage = ""; Verre.lockNow() } }
            Pill { icon: "power_settings_new"; text: "Power"; onClicked: Verre.open("power") }
        }
    }
}
