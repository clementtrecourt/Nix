import QtQuick
import Quickshell.Widgets

// Bottom-left drawer: cover, position in the track, controls, and the line being sung.
Item {
    id: m
    property bool active: false
    required property var player
    anchors.fill: parent
    readonly property real wanted: words.length ? 236 : 148
    readonly property string track: player ? player.trackArtist + "\n" + player.trackTitle : ""

    // Players do not announce their position: ask again while it is on screen.
    Timer { interval: 250; repeat: true; running: m.active && !!m.player?.isPlaying; onTriggered: m.player.positionChanged() }

    // Synced lyrics from lrclib.net, asked for when the drawer opens. Only artist, title and
    // length leave the machine.
    property var found: ({})
    readonly property var words: found[track] ?? []
    readonly property int current: {
        const at = (player?.position ?? 0) + .2
        let i = -1
        while (i + 1 < words.length && words[i + 1].at <= at) i++
        return i
    }
    onActiveChanged: if (active) look()
    onTrackChanged: if (active) look()
    function look() {
        const key = track
        if (!Verre.cfg.lyrics || !player?.trackArtist || !player.trackTitle || found[key]) return
        const keep = list => m.found = Object.assign({}, m.found, { [key]: list })
        keep([])
        const ask = new XMLHttpRequest()
        ask.onreadystatechange = () => {
            if (ask.readyState !== XMLHttpRequest.DONE || ask.status !== 200) return
            let hits = []
            try { hits = JSON.parse(ask.responseText) } catch (e) { return }
            const span = m.player?.lengthSupported ? m.player.length : 0
            const best = hits.filter(h => h.syncedLyrics && (!span || Math.abs(h.duration - span) < 8))[0]
            if (!best) return
            keep(best.syncedLyrics.split("\n").map(l => /^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/.exec(l)).filter(x => x)
                .map(x => ({ at: x[1] * 60 + +x[2], text: x[3] })))
        }
        ask.open("GET", "https://lrclib.net/api/search?artist_name=" + encodeURIComponent(player.trackArtist) + "&track_name=" + encodeURIComponent(player.trackTitle))
        ask.send()
    }
    function time(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }

    ClippingRectangle {
        id: cover
        x: 22; y: 20
        width: 108; height: 108; radius: 24
        color: Verre.raised
        Text { anchors.centerIn: parent; text: "music_note"; font.family: Verre.icons; font.pixelSize: 40; color: Verre.accent; visible: art.status !== Image.Ready }
        Image { id: art; anchors.fill: parent; source: m.player?.trackArtUrl ?? ""; sourceSize: Qt.size(216, 216); fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false }
    }
    Column {
        anchors { left: cover.right; leftMargin: 18; right: parent.right; rightMargin: 24; top: cover.top }
        spacing: 4
        Text { width: parent.width; elide: Text.ElideRight; text: m.player?.trackTitle || "Music"; textFormat: Text.PlainText; color: Verre.ink; font.family: Verre.face; font.pixelSize: 18; font.weight: Font.Medium }
        Text { width: parent.width; elide: Text.ElideRight; text: m.player?.trackArtist || "Nothing playing"; textFormat: Text.PlainText; color: Verre.mute; font.family: Verre.face; font.pixelSize: 13 }
        Row {
            width: parent.width; spacing: 10
            visible: !!m.player?.lengthSupported && m.player.length > 0
            Text { id: now; anchors.verticalCenter: parent.verticalCenter; text: m.time(m.player?.position ?? 0); color: Verre.mute; font.family: Verre.face; font.pixelSize: 11 }
            Squiggle {
                playing: !!m.player?.isPlaying; shown: m.active
                width: parent.width - now.width - total.width - 20
                value: m.player?.length > 0 ? m.player.position / m.player.length : 0
                onMoved: to => { if (m.player?.canSeek) m.player.position = to * m.player.length }
            }
            Text { id: total; anchors.verticalCenter: parent.verticalCenter; text: m.time(m.player?.length ?? 0); color: Verre.mute; font.family: Verre.face; font.pixelSize: 11 }
        }
        Row {
            spacing: 8
            Pill { icon: "skip_previous"; enabled: !!m.player?.canGoPrevious; onClicked: m.player.previous() }
            Pill { icon: m.player?.isPlaying ? "pause" : "play_arrow"; on: true; enabled: !!m.player?.canTogglePlaying; onClicked: m.player.togglePlaying() }
            Pill { icon: "skip_next"; enabled: !!m.player?.canGoNext; onClicked: m.player.next() }
        }
    }
    Column {
        anchors { left: parent.left; right: parent.right; top: cover.bottom; margins: 24; topMargin: 16 }
        visible: m.words.length > 0
        spacing: 5
        Repeater {
            model: 3
            delegate: Text {
                required property int index
                width: parent.width; elide: Text.ElideRight
                text: m.words[m.current + index]?.text || (index === 0 ? "♪" : "")
                textFormat: Text.PlainText
                color: index === 0 ? Verre.accent : Verre.mute
                font.family: Verre.face; font.pixelSize: index === 0 ? 17 : 13
            }
        }
    }
}
