pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import "."

// The music player: one socket, any player in it. Super+M, the playback
// keys, the centre island, the launchers' chip and its drawer all come
// here, and none of them knows which app it is.
//
// The player is named by ~/.config/hypr/music.json, gitignored like
// private.lua and written by scripts/music.py's picker, which Super+M
// opens when there is none. Only `desktop` is required:
//
//   {
//     "desktop": "com.spotify.Client",  its desktop entry
//     "label": "Spotify",               default: the entry's name
//     "icon": "~/x.svg",                a path, or an icon name;
//                                       default: the entry's icon
//     "class": "spotify",               default: StartupWMClass, or `desktop`
//     "process": "spotify",             default: from the entry's command
//     "player": "spotify",              its MPRIS name, for a player that
//                                       doesn't publish its desktop entry
//     "toggle": "app --toggle",         shows or hides it; default: its
//                                       window is set aside on special:music
//     "background": "app --background", starts it with no window: at login
//                                       (scripts/music.py start), and by Play
//     "actions": [                      more rows in the drawer
//       { "label": "Do it", "glyph": "\uEE06", "command": "app --do-it" }
//     ]
//   }
//
// In demo mode the player is DemoState's and the chip goes: no app of the
// user's in a screenshot.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string script: root.home + "/.config/hypr/scripts/music.py"
    readonly property string aside: "special:music"

    property var config: null
    readonly property bool configured: root.config !== null
    readonly property string desktop: root.configured ? root.config.desktop : ""

    // The entries load after the first look at them: reading the model here
    // runs this again once they are in.
    readonly property var entry: {
        const loaded = DesktopEntries.applications.values.length;
        return loaded && root.desktop !== "" ? DesktopEntries.byId(root.desktop) : null;
    }

    function str(key) {
        const v = root.config ? root.config[key] : undefined;
        return typeof v === "string" ? v : "";
    }

    function iconUrl(icon) {
        if (icon.startsWith("~/")) return "file://" + root.home + icon.slice(1);
        if (icon.startsWith("/")) return "file://" + icon;
        return Quickshell.iconPath(icon, "audio-x-generic");
    }

    // The process an entry's command ends up as: Flatpak names it apart.
    function processOf(command) {
        const flatpak = command.find(a => a.startsWith("--command="));
        const bin = flatpak ? flatpak.slice(10) : (command[0] || "");
        return /(^|\/)(flatpak|env|sh|bash|snap)$/.test(bin) ? "" : bin.split("/").pop();
    }

    // The chip's app, in the shape of LauncherActionsState.knownApps.
    readonly property var app: {
        if (!root.configured || DemoState.active) return null;
        const e = root.entry;
        const names = [root.str("class") || (e && e.startupClass) || root.desktop, root.desktop]
            .map(n => n.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"));
        return {
            pattern: new RegExp("^(" + names.join("|") + ")$", "i"),
            label: root.str("label") || (e && e.name) || root.desktop,
            image: root.iconUrl(root.str("icon") || (e && e.icon) || root.desktop),
            // The kernel keeps 15 characters of a process's name.
            process: (root.str("process") || (e ? root.processOf(e.command) : "")).slice(0, 15),
            desktop: root.desktop,
            music: true
        };
    }

    readonly property var actions: {
        const list = root.config ? root.config.actions : null;
        return Array.isArray(list)
            ? list.filter(a => a && typeof a.label === "string" && typeof a.command === "string") : [];
    }

    FileView {
        path: root.home + "/.config/hypr/music.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let c;
            try {
                c = JSON.parse(text());
            } catch (e) {
                // Mid-save or a typo: keep the player until it parses.
                console.warn("[music] " + path + ": " + e);
                return;
            }
            if (!c || typeof c.desktop !== "string" || c.desktop === "") {
                console.warn("[music] " + path + ": no \"desktop\"");
                return;
            }
            c.desktop = c.desktop.replace(/\.desktop$/, "");
            root.config = c;
            if (root._showNext) {
                root._showNext = false;
                root.show();
            }
        }
        onLoadFailed: root.config = null
    }

    // ---- what plays ----------------------------------------------------

    function isOwn(p) {
        if (!root.configured) return false;
        if (p.desktopEntry && p.desktopEntry.toLowerCase() === root.desktop.toLowerCase()) return true;
        const name = root.str("player");
        const bus = "org.mpris.MediaPlayer2." + name;
        return name !== "" && (p.dbusName === bus || p.dbusName.startsWith(bus + "."));
    }

    // playerctld is a proxy for the others, with nothing of its own.
    readonly property var players: Mpris.players.values.filter(p => p.dbusName.indexOf("playerctld") === -1)
    readonly property var own: root.players.find(p => root.isOwn(p)) || null

    // The player everything shows and drives: what is playing (the user's
    // own first), else the user's own, else whichever is there.
    readonly property var player: {
        if (DemoState.active) return DemoState.player;
        if (root.own && root.own.isPlaying) return root.own;
        return root.players.find(p => p.isPlaying) || root.own || root.players[0] || null;
    }

    // With no player at all, Play starts the user's own, then plays.
    property bool _playNext: false
    onOwnChanged: {
        if (!root._playNext || !root.own) return;
        settle.restart();
    }
    // A player takes its name on the bus a moment before its track is ready.
    Timer {
        id: settle
        interval: 600
        onTriggered: {
            if (root._playNext && root.own && !root.own.isPlaying) root.own.togglePlaying();
            root._playNext = false;
        }
    }
    Timer {
        id: playGivesUp
        interval: 10000
        onTriggered: root._playNext = false
    }

    function playPause() {
        if (root.player) {
            root.player.togglePlaying();
        } else if (root.configured) {
            root._playNext = true;
            playGivesUp.restart();
            if (root.str("background") !== "") root.run(root.str("background"));
            else LauncherActionsState.launch(root.app);
        }
    }
    function next() { if (root.player && root.player.canGoNext) root.player.next(); }
    function previous() { if (root.player && root.player.canGoPrevious) root.player.previous(); }

    // ---- its window ----------------------------------------------------

    function run(command) {
        LauncherActionsState.exec(["sh", "-c", command]);
    }

    property bool _showNext: false
    Process {
        id: picker
        command: ["python3", root.script, "pick"]
        // Closed without a choice: nothing to show.
        onExited: code => { if (code !== 0) root._showNext = false; }
    }
    function pick(show) {
        root._showNext = show;
        picker.running = true;
    }

    // In front already: out of the way. Anywhere else: in front.
    function toggle() {
        if (!root.app) {
            if (!root.configured) root.pick(true);
            return;
        }
        if (root.str("toggle") !== "") {
            root.run(root.str("toggle"));
            return;
        }
        const w = LauncherActionsState.windowOf(root.app.label);
        const front = Hyprland.activeToplevel;
        if (w && front && front.address === w.address)
            LauncherActionsState.dispatch("hl.dsp.window.move({ workspace = '" + root.aside
                + "', follow = false, window = '" + LauncherActionsState.selector(w.address) + "' })");
        else
            root.show();
    }

    function show() {
        if (root.app) LauncherActionsState.open(root.app.label);
    }

    // The centre island's right click: the window of what it shows.
    function raise() {
        const p = root.player;
        if (!p) return;
        if (p === root.own) root.show();
        else if (p.canRaise) p.raise();
    }

    IpcHandler {
        target: "music"

        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }   // `show` is a word of qs ipc
        function playPause(): void { root.playPause(); }
        function next(): void { root.next(); }
        function previous(): void { root.previous(); }
        function pick(): void { root.pick(false); }
    }
}
