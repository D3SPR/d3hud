pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// The player worth showing: whichever is playing, else the last one that was.
Singleton {
    id: root

    property MprisPlayer last: null
    readonly property MprisPlayer player: {
        const ps = Mpris.players.values;
        const playing = ps.find(p => p.isPlaying);
        if (playing) return playing;
        if (last && ps.indexOf(last) !== -1) return last;
        return ps.length ? ps[0] : null;
    }
    readonly property bool present: player !== null && player.trackTitle !== ""

    signal trackChanged

    onPlayerChanged: if (player && player.isPlaying) last = player

    Connections {
        target: root.player
        function onTrackTitleChanged() { announce.restart(); }
        function onIsPlayingChanged() { if (root.player.isPlaying) root.last = root.player; }
    }

    // Title, artist and art arrive as separate property changes; settle
    // first so the toast doesn't flash half-updated metadata.
    Timer {
        id: announce
        interval: 250
        onTriggered: if (root.present && root.player.isPlaying) root.trackChanged()
    }
}
