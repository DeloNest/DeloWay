pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// MusicService — the one "what is playing" for the whole shell.
//
// Picks the MPRIS player the capsules show (the Notch home and the Time capsule's Today
// page follow the same one): the preferred player from Settings when it has media, else a
// music app that is playing, else the one already shown while it still has media (so a
// pause does not jump to another app), else any music app with a track loaded. Browser
// tabs (videos, ads) never count. Event-driven: no polling here; a view that shows the
// position runs its own short timer only while visible.
Singleton {
    id: root

    property var player: null
    readonly property bool hasPlayer: player !== null && (player.isPlaying || (player.trackTitle && player.trackTitle.trim().length > 0))
    readonly property bool isPlaying: hasPlayer && player.isPlaying
    // Transport controls follow what the player actually supports.
    readonly property bool canPrev: hasPlayer && Boolean(player.canGoPrevious)
    readonly property bool canNext: hasPlayer && Boolean(player.canGoNext)
    readonly property bool canPlay: hasPlayer && (Boolean(player.canPlay) || Boolean(player.canTogglePlaying))
    readonly property bool canPause: hasPlayer && (Boolean(player.canPause) || Boolean(player.canTogglePlaying))
    readonly property bool canToggle: isPlaying ? canPause : canPlay
    readonly property bool canSeek: hasPlayer && Boolean(player.canSeek) && length > 0

    readonly property string title: hasPlayer && player.trackTitle ? player.trackTitle : ""
    readonly property string artist: hasPlayer && player.trackArtist ? player.trackArtist : ""
    readonly property string album: hasPlayer && player.trackAlbum ? player.trackAlbum : ""
    readonly property string artUrl: hasPlayer && player.trackArtUrl ? player.trackArtUrl : ""
    readonly property string appName: hasPlayer && player.identity ? player.identity : ""
    readonly property real length: (player && player.length !== undefined && player.length > 0) ? player.length : 0

    function togglePlaying() { if (root.canToggle) root.player.togglePlaying(); }
    function next() { if (root.canNext) root.player.next(); }
    function previous() { if (root.canPrev) root.player.previous(); }
    function seek(sec) { if (root.canSeek) root.player.position = Math.max(0, Math.min(root.length, sec)); }
    function position() { return (root.player && root.player.position !== undefined) ? root.player.position : 0; }

    function formatTime(sec) {
        if (!sec || isNaN(sec) || sec <= 0) return I18n.digits("0:00");
        const m = Math.floor(sec / 60);
        const s = Math.floor(sec % 60);
        return I18n.digits(m + ":" + (s < 10 ? "0" : "") + s);
    }

    readonly property var browserBlocklist: ["brave", "chrome", "chromium", "firefox", "opera", "vivaldi",
                                             "edge", "epiphany", "zen", "floorp", "librewolf", "tor", "helium"]
    readonly property var musicAllowlist: ["spotify", "amberol", "rhythmbox", "strawberry", "clementine",
                                           "elisa", "audacious", "lollypop", "feishin", "cmus", "mpd",
                                           "deadbeef", "tauon", "tidal", "deezer", "apple", "quodlibet",
                                           "sayonara", "cantata", "pragha", "gmusicbrowser", "vlc", "mpv"]

    function isMusicPlayer(p) {
        if (!p) return false;
        const d = (p.desktopEntry || "").toLowerCase().replace(/\.desktop$/, "");
        const id = (p.identity || "").toLowerCase();
        const dbus = (p.dbusName || "").toLowerCase();
        const has = (w) => d.includes(w) || id.includes(w) || dbus.includes(w);
        for (const b of root.browserBlocklist)
            if (has(b)) return false;
        const pref = (ConfigManager.musicPreferredPlayer || "auto").toLowerCase().replace(/\.desktop$/, "");
        if (pref !== "auto" && has(pref)) return true;
        for (const m of root.musicAllowlist)
            if (has(m)) return true;
        return false;
    }

    function hasMedia(p) {
        if (!p || !root.isMusicPlayer(p)) return false;
        return p.isPlaying || Boolean(p.trackTitle && p.trackTitle.trim().length > 0);
    }

    function update() {
        const values = (Mpris.players && Mpris.players.values) ? Mpris.players.values : [];
        if (!values || values.length === 0) { root.player = null; return; }

        const pref = (ConfigManager.musicPreferredPlayer || "auto").toLowerCase().replace(/\.desktop$/, "");
        if (pref !== "auto") {
            for (const p of values) {
                if (!p) continue;
                const d = (p.desktopEntry || "").toLowerCase().replace(/\.desktop$/, "");
                const ident = (p.identity || "").toLowerCase();
                if ((d === pref || ident === pref || (d && pref.includes(d))) && root.hasMedia(p)) {
                    if (root.player !== p) root.player = p;
                    return;
                }
            }
        }
        for (const p of values) {
            if (p && root.isMusicPlayer(p) && p.isPlaying) {
                if (root.player !== p) root.player = p;
                return;
            }
        }
        if (root.player && root.hasMedia(root.player) && values.indexOf(root.player) >= 0)
            return;
        for (const p of values) {
            if (root.hasMedia(p)) { root.player = p; return; }
        }
        root.player = null;
    }

    Connections {
        target: ConfigManager
        function onMusicPreferredPlayerChanged() { root.update(); }
    }

    Instantiator {
        model: Mpris.players
        delegate: Connections {
            target: modelData
            function onIsPlayingChanged() { root.update(); }
            function onPlaybackStateChanged() { root.update(); }
            function onTrackTitleChanged() { root.update(); }
        }
        onObjectAdded: root.update()
        onObjectRemoved: root.update()
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() { root.update(); }
    }

    Component.onCompleted: root.update()
}
