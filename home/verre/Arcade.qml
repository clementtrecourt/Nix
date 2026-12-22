import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// The games: the desktop dissolves into the scene of the chosen one and the whole shell takes its
// colours. Covers are slabs of glass standing on the frame. Keyboard, mouse or controller.
Item {
    id: a
    required property var panel
    property bool active: false
    anchors.fill: parent
    readonly property real unit: Math.min(width / 1920, height / 1080)

    // ---- which games
    property string shop: ""
    readonly property var kept: Play.games.filter(g => !g.hide)
    readonly property var shops: ["", ...Array.from(new Set(kept.map(g => g.source))).sort(), ...(kept.length < Play.games.length ? ["Hidden"] : [])]
    onShopsChanged: if (!shops.includes(shop)) shop = ""
    readonly property string query: field.text.trim().toLowerCase()
    readonly property var shown: (shop === "Hidden" ? Play.games.filter(g => g.hide) : kept).filter(g => (!shop || shop === "Hidden" || g.source === shop) && (!query || g.name.toLowerCase().split(/[\s:\-'’]+/).some(w => w.startsWith(query)) || g.name.toLowerCase().includes(query)))
    property int at: 0
    // On its way, then there: it stays on stage until the curtain falls.
    property var landed: null
    Connections { target: Play; function onArrived() { if (a.active && a.leaving > 0) a.landed = Play.current.game } }
    readonly property var subject: Play.pending ?? landed
    readonly property var chosen: subject ?? shown[Math.min(at, shown.length - 1)] ?? null
    // The list also changes by itself (a picture arrives, a game is pinned): the choice stays on
    // its game then, and only starts over for another search or store.
    property string asked: ""
    property string held: ""
    onShownChanged: {
        const same = shop + "|" + query, i = same === asked ? shown.findIndex(g => g.id === held) : 0
        asked = same
        at = i >= 0 ? i : Math.max(0, Math.min(at, shown.length - 1))
        if (i < 1) pos = at
        held = shown[at]?.id ?? ""
    }
    function move(n) {
        if (subject || !shown.length) return
        const to = Math.max(0, Math.min(shown.length - 1, at + n))
        if (to === at) { nudge.to = n > 0 ? .16 : -.16; bump.restart(); return }
        at = to
        Verre.sound("tick")
    }
    // Where the row is; follows the choice like something heavy on a spring.
    property real pos: 0
    Behavior on pos { enabled: a.up; SpringAnimation { spring: 5.2; damping: .42; mass: .7; epsilon: .001 } }
    onAtChanged: { pos = at; held = shown[at]?.id ?? ""; gleam.restart() }
    // The row fills the screen instead of trailing off one side of it: few games stand in the
    // middle together, and the ends of a long row leave the middle.
    function reach(n) { return n <= 0 ? 0 : Math.min(800, n < 1 ? 238 * n : 238 + (n - 1) * 172) }
    readonly property real slide: Math.max(-330, Math.min(330, (reach(pos) - reach(shown.length - 1 - pos)) / 2)) * (1 - leaving)
    // Light crosses the chosen cover once it has arrived.
    property real shine: 0
    SequentialAnimation {
        id: gleam
        ScriptAction { script: a.shine = 0 }
        PauseAnimation { duration: Verre.ms(340) }
        NumberAnimation { target: a; property: "shine"; from: 0; to: 1; duration: Verre.ms(950); easing.type: Easing.InOutSine }
        ScriptAction { script: a.shine = 0 }
    }
    property real push: 0
    SequentialAnimation { id: bump; NumberAnimation { id: nudge; target: a; property: "push"; duration: 80; easing.type: Easing.OutQuad } NumberAnimation { target: a; property: "push"; to: 0; duration: 460; easing.type: Easing.OutElastic } }
    function nextShop(n) { const i = shops.indexOf(shop); shop = shops[(i + n + shops.length) % shops.length] }

    // ---- coming and going
    property bool up: false
    property real shownness: 0         // everything that is not the scene
    visible: scenes.some(s => s.open > 0) || shownness > 0
    onActiveChanged: {
        if (active) {
            shut.stop()
            Play.refresh()
            field.text = ""; shop = ""
            field.input.forceActiveFocus()
            origin = Qt.point(.5, 1)
            landed = null
            at = 0; pos = 0; held = ""      // on the last one played, once the list is fresh
            change()
            grow.restart()
            up = true
            gleam.restart()
            Verre.sound("open")
        } else {
            grow.stop(); up = false
            shut.restart()
            Verre.previewThumb = ""
        }
    }
    NumberAnimation { id: grow; target: a; property: "shownness"; to: 1; duration: Verre.ms(720); easing.type: Easing.OutCubic }
    ParallelAnimation {
        id: shut
        NumberAnimation { target: a; property: "shownness"; to: 0; duration: Verre.ms(260); easing.type: Easing.InCubic }
        NumberAnimation { targets: a.scenes; property: "open"; to: 0; duration: Verre.ms(520); easing.type: Easing.BezierSpline; easing.bezierCurve: [.4, 0, .2, 1, 1, 1] }
        onFinished: { for (const s of a.scenes) { s.open = 0; s.game = null } a.leaving = 0; a.landed = null }
    }

    // ---- scenes: two, taking turns
    property point origin: Qt.point(.5, 1)
    readonly property var scenes: [one, two]
    property int front: 0
    onChosenChanged: if (active) scene.restart()
    Timer { id: scene; interval: 130; onTriggered: a.change() }
    function change() {
        const game = chosen
        if (!active) return
        Verre.previewThumb = game?.cover || game?.hero || ""
        if (Play.byPad) lamp.restart()
        const cur = scenes[front], next = scenes[1 - front]
        if (cur.open > 0 && cur.game?.id === game?.id) return
        spread.stop()
        cur.z = 0; next.z = 1
        if (cur.open > 0) cur.open = 1
        next.game = game; next.centre = origin; next.open = 0.0001
        front = 1 - front
        spread.target = next
        spread.duration = Verre.ms(cur.open > 0 ? 900 : 760)
        spread.restart()
        origin = Qt.point(.5 + slide * unit / width, .76)
    }
    NumberAnimation { id: spread; property: "open"; to: 1; easing.type: Easing.BezierSpline; easing.bezierCurve: [.3, 0, .15, 1, 1, 1]; onFinished: { const old = a.scenes[1 - a.front]; old.open = 0; old.game = null } }
    // Breathes while it is looked at; the pointer shifts it a little.
    property real breath: 0
    NumberAnimation on breath { running: a.active; from: 0; to: 2 * Math.PI; duration: 38000; loops: Animation.Infinite }
    HoverHandler { id: eye; enabled: a.active }
    property real lookX: eye.hovered ? eye.point.position.x / width - .5 : 0
    property real lookY: eye.hovered ? eye.point.position.y / height - .5 : 0
    Behavior on lookX { SmoothedAnimation { velocity: -1; duration: 500 } }
    Behavior on lookY { SmoothedAnimation { velocity: -1; duration: 500 } }

    component Scene: Item {
        id: s
        property var game: null
        property real open: 0
        property point centre: Qt.point(.5, 1)
        anchors.fill: parent
        visible: open > 0
        Image {
            id: art
            anchors.fill: parent; visible: false
            source: s.game?.hero || s.game?.cover ? "file://" + (s.game.hero || s.game.cover) : Verre.cfg.wallpaperThumb ? "file://" + Verre.cfg.wallpaperThumb : ""
            sourceSize.width: s.game?.hero ? 1920 : 480
            fillMode: Image.PreserveAspectCrop; asynchronous: false; cache: false
        }
        ShaderEffectSource { id: skin; sourceItem: s.visible ? art : null; live: false; mipmap: true; visible: false; onSourceItemChanged: scheduleUpdate() }
        Connections { target: art; function onStatusChanged() { skin.scheduleUpdate() } }
        ShaderEffect {
            anchors.fill: parent
            property var source: skin
            property color accent: Verre.accent
            property size full: Qt.size(width, height)
            property point centre: s.centre
            property point drift: Qt.point(14 * Math.sin(a.breath) - 26 * a.lookX, 9 * Math.sin(2 * a.breath) - 16 * a.lookY)
            property real open: s.open
            property real reach: Math.hypot(Math.max(centre.x, 1 - centre.x) * width, Math.max(centre.y, 1 - centre.y) * height)
            // A cover or the wallpaper stretched to the screen only gives its colours.
            property real soft: Math.max(s.game?.hero ? 0 : .8, a.leaving * .75)
            property real aim: s.game?.aim ?? 0
            property real dim: .35 * a.leaving + (s.game ? 0 : .45)
            fragmentShader: Qt.resolvedUrl("shaders/stage.frag.qsb")
        }
    }
    MouseArea { anchors.fill: parent; enabled: a.active; onClicked: Verre.stage = ""; onWheel: event => a.move(event.angleDelta.y < 0 ? 1 : -1) }
    // Their own stack: which is on top changes, but never over what follows.
    Item { anchors.fill: parent; Scene { id: one } Scene { id: two } }

    // ---- starting a game: the others drop away, its cover comes forward
    readonly property bool launching: active && subject !== null
    property real leaving: 0
    Behavior on leaving { enabled: a.active; NumberAnimation { duration: Verre.ms(900); easing.type: Easing.BezierSpline; easing.bezierCurve: [.3, 0, .1, 1, 1, 1] } }
    onLaunchingChanged: if (active) leaving = launching ? 1 : 0

    // ---- title
    Item {
        id: head
        z: 30
        // Where the scene has room for it (control/games.py, quiet).
        readonly property int aim: game?.aim ?? 0
        x: a.width * (.5 + .255 * aim) - width / 2
        y: a.height * .245 + 26 * (1 - a.shownness)
        width: (aim ? 720 : 900) * a.unit; height: 210 * a.unit
        opacity: a.shownness * (1 - a.leaving)
        visible: a.shown.length > 0
        // Fades through when the game changes, not with it.
        property var game: null
        property real there: 1
        Connections { target: a; function onChosenChanged() { if (a.chosen?.id !== head.game?.id) swap.restart(); else head.game = a.chosen } }
        SequentialAnimation {
            id: swap
            NumberAnimation { target: head; property: "there"; to: 0; duration: Verre.ms(110) }
            ScriptAction { script: head.game = a.chosen }
            NumberAnimation { target: head; property: "there"; to: 1; duration: Verre.ms(420); easing.type: Easing.OutCubic }
        }
        Image {
            id: logo
            anchors.fill: parent
            source: head.game?.logo ? "file://" + head.game.logo : ""
            fillMode: Image.PreserveAspectFit; verticalAlignment: Image.AlignBottom
            asynchronous: true; cache: false; mipmap: true
            opacity: head.there; scale: .96 + .04 * head.there
        }
        Text {
            anchors.fill: parent
            visible: logo.status !== Image.Ready
            opacity: head.there; scale: .96 + .04 * head.there
            text: head.game?.name ?? ""; textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignBottom
            wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            fontSizeMode: Text.Fit; minimumPixelSize: 34; font.pixelSize: 92 * a.unit
            font.family: Verre.face; font.weight: Font.DemiBold; font.letterSpacing: -2 * a.unit
            color: Verre.ink
        }
    }
    Rectangle {
        anchors { horizontalCenter: head.horizontalCenter; top: head.bottom; topMargin: 22 * a.unit }
        z: 30
        width: facts.width + 12; height: 58; radius: 29
        // Glass of its own: the scene behind can be of any brightness.
        color: Qt.alpha(Verre.surface, .74)
        border { width: 1; color: Qt.alpha(Verre.accent, .20) }
        opacity: head.opacity * head.there
        visible: head.visible
        Row {
            id: facts
            x: 6; anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            Pill { size: 46; icon: "play_arrow"; text: "Play"; on: true; onClicked: Play.play(a.chosen) }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: [Play.ago(head.game?.last ?? 0), head.game?.minutes ? Play.span(head.game.minutes) : "", a.shops.length > 2 ? head.game?.source ?? "" : ""].filter(t => t).join("  ·  ")
                color: Qt.alpha(Verre.ink, .88); font.family: Verre.face; font.pixelSize: 16
            }
            // The last seven days, today on the right.
            Row {
                id: week
                readonly property var days: head.game?.week ?? []
                readonly property int most: Math.max(30, ...days)
                readonly property int sum: days.reduce((t, m) => t + m, 0)
                visible: sum > 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Repeater {
                    model: week.days.length
                    delegate: Item {
                        required property int index
                        width: 6; height: 26
                        Rectangle { anchors.bottom: parent.bottom; width: 6; radius: 3; height: 6 + 20 * (week.days[parent.index] ?? 0) / week.most; color: week.days[parent.index] ? Verre.accent : Qt.alpha(Verre.ink, .18) }
                    }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; leftPadding: 8; text: Play.span(week.sum) + " this week"; color: Qt.alpha(Verre.ink, .70); font.family: Verre.face; font.pixelSize: 14 }
            }
            Item { width: 6; height: 1 }
        }
    }

    // ---- covers
    readonly property real coverW: 292 * unit
    readonly property real coverH: 438 * unit
    readonly property real floor: height - Verre.frame - 20 * unit
    Repeater {
        model: a.visible ? a.shown.length : 0
        delegate: Item {
            id: slab
            required property int index
            readonly property var game: a.shown[index]
            readonly property real d: index - a.pos - a.push
            // One started from elsewhere than the middle comes to the middle all the same.
            readonly property real away: Math.min(1, Math.abs(d)) * (1 - lead)
            readonly property real side: d < 0 ? -1 : 1
            readonly property bool near: mine || Math.abs(d) < 8.5
            readonly property bool mine: !!a.subject && a.leaving > 0 && game?.id === a.subject.id
            // Each a little after the one before it.
            readonly property real rise: Math.max(0, Math.min(1, a.shownness * 1.7 - Math.abs(d) * .12))
            readonly property real drop: mine ? 0 : Math.max(0, Math.min(1, a.leaving * 1.8 - Math.abs(d) * .14))
            readonly property real lead: mine ? a.leaving : 0
            z: mine ? 40 : 20 - Math.abs(d)
            visible: near && (rise > 0 || active)
            width: a.coverW; height: a.coverH
            x: a.width / 2 + (a.slide + side * (away * 238 + Math.max(0, Math.abs(d) - 1) * 172 * (1 - lead))) * a.unit - width / 2
            y: (a.floor - height + (1 - rise) * (1 - rise) * 560 * a.unit + drop * drop * 640 * a.unit) * (1 - lead) + (a.height * .47 - height / 2) * lead
            transformOrigin: Item.Bottom
            scale: 1 - .30 * away + .06 * lead
            opacity: mine ? 1 : Math.max(0, Math.min(1, 8.5 - Math.abs(d)))
            property real lean: tap.containsMouse && away < .3 ? (tap.mouseX / width - .5) * 16 : 0
            Behavior on lean { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            transform: Rotation { origin.x: slab.width / 2; origin.y: slab.height / 2; axis { x: 0; y: 1; z: 0 } angle: -slab.side * slab.away * 27 + slab.lean + (1 - slab.away) * 2.2 * Math.sin(a.breath * 6) }
            Image {
                id: cover
                width: 480; height: 720; visible: false
                source: slab.near && slab.game?.cover ? "file://" + slab.game.cover : ""
                asynchronous: true; cache: false; mipmap: true
            }
            ShaderEffect {
                readonly property real pad: 44
                anchors { fill: parent; margins: -pad }
                property var source: cover
                property color accent: Verre.accent
                property size full: Qt.size(width, height)
                property vector2d sun: Verre.sun
                property real tilt: Math.max(-1, Math.min(1, -slab.d * .8 + slab.lean / 20 + a.push * 3))
                property real chosen: 1 - slab.away
                property real shine: slab.away < .5 ? a.shine : 0
                property real has: cover.status === Image.Ready ? 1 : 0
                Behavior on has { NumberAnimation { duration: 260 } }
                fragmentShader: Qt.resolvedUrl("shaders/slab.frag.qsb")
            }
            Text {
                visible: cover.status !== Image.Ready
                anchors { fill: parent; margins: 34 * a.unit }
                text: slab.game?.name ?? ""; textFormat: Text.PlainText
                wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: 6
                verticalAlignment: Text.AlignBottom
                font.family: Verre.face; font.pixelSize: 34 * a.unit; font.weight: Font.DemiBold
                color: Qt.alpha(Verre.ink, 1 - .5 * slab.away)
            }
            Rectangle {
                visible: !!slab.game?.pin
                anchors { right: parent.right; top: parent.top; margins: 14 * a.unit }
                width: 38 * a.unit; height: width; radius: width / 2
                color: Qt.alpha(Verre.surface, .7); opacity: 1 - .4 * slab.away
                Text { anchors.centerIn: parent; text: "keep"; font.family: Verre.icons; font.pixelSize: 21 * a.unit; color: Verre.accent }
            }
            MouseArea {
                id: tap
                anchors.fill: parent
                enabled: a.active && !a.launching
                hoverEnabled: true
                onPositionChanged: Play.byPad = false
                onClicked: slab.index === a.at ? Play.play(slab.game) : a.move(slab.index - a.at)
            }
        }
    }
    // What the chosen one stands on: the frame rises to hold it (drawn by Blob.qml).
    readonly property var stand: QtObject {
        readonly property string edge: "bottom"
        readonly property bool live: a.visible && a.shown.length > 0 && a.shownness > .02 && !a.launching
        readonly property real slip: Math.min(1, Math.abs(a.at - a.pos))
        readonly property real shown: -Verre.fillet + (Verre.fillet + 15 * a.unit) * a.shownness * (1 - .75 * slip) * (1 - a.leaving)
        readonly property real bw: a.coverW + 64 - 130 * slip
        readonly property real bh: 200 + Verre.frame + shown
        readonly property real bx: a.width / 2 + a.slide * a.unit - bw / 2 + Math.max(-1, Math.min(1, a.at - a.pos)) * 70
        readonly property real by: a.height - Verre.frame - shown
        readonly property real tip: 30
    }

    // ---- on the way
    Item {
        anchors.centerIn: parent
        width: 760 * a.unit; height: width
        anchors.verticalCenterOffset: -a.height * .03
        visible: a.leaving > .3; opacity: Math.max(0, (a.leaving - .3) / .7) * Math.min(1, a.shownness * 2)
        ShaderEffect {
            anchors.fill: parent
            property color accent: Verre.accent
            property size full: Qt.size(width, height)
            property real ring: 316 * a.unit
            // As long as it usually takes; past that it still advances, slower and slower.
            property real spent: 0
            NumberAnimation on spent { running: a.launching; from: 0; to: 120000; duration: 120000 }
            readonly property real usual: a.subject?.start ?? 0
            readonly property real guess: !usual ? 0 : spent < usual ? .9 * spent / usual : 1 - .1 * Math.exp(1 - spent / usual)
            property real closed: a.landed ? 1 : 0
            Behavior on closed { enabled: a.active; NumberAnimation { duration: Verre.ms(420); easing.type: Easing.OutCubic } }
            property real part: guess + (1 - guess) * closed
            property real phase: 0
            NumberAnimation on phase { running: a.launching; from: 0; to: 20 * Math.PI; duration: 26000; loops: Animation.Infinite }
            fragmentShader: Qt.resolvedUrl("shaders/orbit.frag.qsb")
        }
        Column {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: -16 }
            spacing: 4
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: a.subject?.name ?? ""; textFormat: Text.PlainText; color: Verre.ink; font.family: Verre.face; font.pixelSize: 22; font.weight: Font.Medium }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Play.pending ? (Play.pending.start ? "Usually " + Math.max(1, Math.round(Play.pending.start / 1000)) + " s   ·   " : "") + (Play.byPad ? "○" : "Esc") + "  back to the desktop meanwhile" : "Here it is"; color: Verre.mute; font.family: Verre.face; font.pixelSize: 13 }
        }
    }

    // ---- top: search and shops
    Row {
        id: bar
        z: 30
        anchors.horizontalCenter: parent.horizontalCenter
        y: Verre.frame + 26 - 40 * (1 - a.shownness)
        spacing: 10
        opacity: a.shownness * (1 - a.leaving)
        visible: Play.games.length > 0
        Field {
            id: field
            width: 300; hint: "Find a game"; icon: "stadia_controller"
            input.onTextChanged: Play.byPad = false
            input.Keys.onPressed: event => {
                Play.byPad = false
                if (event.modifiers & Qt.ControlModifier && (event.key === Qt.Key_P || event.key === Qt.Key_H)) { if (!a.launching) Play.mark(a.chosen, event.key === Qt.Key_P ? "pin" : "hide") }
                else if (event.key === Qt.Key_Escape) { if (field.text && !a.launching) field.text = ""; else Verre.stage = "" }
                else if (a.launching) { event.accepted = true; return }
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) a.move(1)
                else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) a.move(-1)
                else if (event.key === Qt.Key_PageDown) a.move(6)
                else if (event.key === Qt.Key_PageUp) a.move(-6)
                else if (event.key === Qt.Key_Home) a.move(-a.at)
                else if (event.key === Qt.Key_End) a.move(a.shown.length - 1 - a.at)
                else if (event.key === Qt.Key_Tab) a.nextShop(1)
                else if (event.key === Qt.Key_Backtab) a.nextShop(-1)
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) Play.play(a.chosen)
                else return
                event.accepted = true
            }
        }
        Repeater {
            model: a.shops.length > 2 ? a.shops : []
            delegate: Pill { required property string modelData; size: 46; text: modelData || "All"; on: a.shop === modelData; onClicked: a.shop = modelData }
        }
    }
    Connections {
        target: Play
        enabled: a.active
        function onPushed(name) {
            if (name === "east") Verre.stage = ""
            else if (a.launching) return
            else if (name === "left" || name === "right") a.move(name === "left" ? -1 : 1)
            else if (name === "l1" || name === "r1") a.nextShop(name === "l1" ? -1 : 1)
            else if (name === "north") Play.mark(a.chosen, "pin")
            else if (name === "south" || name === "start") Play.play(a.chosen)
        }
    }
    Text {
        anchors { left: parent.left; leftMargin: Verre.frame + 40; verticalCenter: bar.verticalCenter }
        z: 30
        opacity: a.shownness * (1 - a.leaving)
        visible: a.shown.length > 6
        text: (a.at + 1) + " / " + a.shown.length
        color: Qt.alpha(Verre.ink, .82); font.family: Verre.face; font.pixelSize: 15
    }
    Row {
        anchors { right: parent.right; rightMargin: Verre.frame + 34; verticalCenter: bar.verticalCenter }
        z: 30
        spacing: 16
        opacity: a.shownness * (1 - a.leaving)
        visible: a.shown.length > 0
        Repeater {
            model: [
                Play.byPad ? ["✕", "Play"] : ["↵", "Play"],
                ...(a.shops.length > 2 ? [Play.byPad ? ["L1 R1", "Store"] : ["Tab", "Store"]] : []),
                ...(a.shown.length > 1 ? [[Play.byPad ? "△" : "Ctrl P", a.chosen?.pin ? "Unpin" : "Pin"]] : []),
                ...(Play.byPad ? [["○", "Back"]] : [["Ctrl H", a.chosen?.hide ? "Show" : "Hide"]])
            ]
            delegate: Row {
                required property var modelData
                spacing: 7
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(26, cap.implicitWidth + 14); height: 26; radius: 9
                    color: Qt.alpha(Verre.surface, .62); border { width: 1; color: Qt.alpha(Verre.accent, .28) }
                    Text { id: cap; anchors.centerIn: parent; text: modelData[0]; color: Verre.accent; font.family: Verre.face; font.pixelSize: 12 }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: modelData[1]; color: Qt.alpha(Verre.ink, .82); font.family: Verre.face; font.pixelSize: 13 }
            }
        }
    }

    // ---- nothing to show
    Column {
        anchors.centerIn: parent
        spacing: 16
        visible: Play.known && !a.shown.length
        opacity: a.shownness
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "stadia_controller"; font.family: Verre.icons; font.pixelSize: 72; color: Verre.accent }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Play.games.length ? "No game by that name" : "No games on this machine yet"; color: Verre.ink; font.family: Verre.face; font.pixelSize: 34; font.weight: Font.Medium }
        Text { visible: !Play.games.length; anchors.horizontalCenter: parent.horizontalCenter; horizontalAlignment: Text.AlignHCenter; text: "Whatever Steam, Heroic or Lutris installs shows up by itself,\nand so do roms placed in ~/Games."; color: Qt.alpha(Verre.ink, .7); font.family: Verre.face; font.pixelSize: 16; lineHeight: 1.3 }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            visible: !Play.games.length
            Repeater {
                model: ["steam", "com.heroicgameslauncher.hgl", "net.lutris.Lutris"].map(id => DesktopEntries.heuristicLookup(id)).filter(e => e)
                delegate: Pill { required property var modelData; size: 46; icon: "open_in_new"; text: "Open " + modelData.name.split(" ")[0]; onClicked: { Verre.stage = ""; Verre.launch(modelData.command) } }
            }
        }
    }

    // The controller's light takes the colour too, where dualsensectl is installed.
    Timer {
        id: lamp
        interval: 350
        onTriggered: {
            const c = Verre.accentTarget, v = x => String(Math.round(x * 255))
            Quickshell.execDetached(["sh", "-c", 'command -v dualsensectl >/dev/null && dualsensectl lightbar "$1" "$2" "$3"', "sh", v(c.r), v(c.g), v(c.b)])
        }
    }
}
