pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."

// The drawer behind the Launchers chips -- same panelOpen/activeScreen/
// close shape as the four toolsIsland states beside it, hosted by its own
// island (launchersIsland in shell.qml) rather than by TOOLS.
//
// Why it exists at all: a Launchers chip had exactly one action, focus,
// and for an app that hides instead of quitting that is a dead end. Two
// facts, both measured on this machine rather than assumed:
//
//   * ~/.config/discord/settings.json carries no MINIMIZE_TO_TRAY key, so
//     Discord runs with its default (on) -- closing the window HIDES it.
//   * `busctl --user` lists no StatusNotifierWatcher at all. Nothing on
//     this session hosts a tray, so Discord's tray icon never appears and
//     the hidden window has no way back, and no "Quit Discord" menu.
//
// So the window is unreachable and the app unquittable by any route the
// desktop offers -- except this bar, which knows the toplevel is there.
// Hence three actions rather than one, and hence QUIT being a signal to
// the process rather than a window close: closing the window is precisely
// the thing that does not quit these apps.
//
// The pid comes from Hyprland's own client list (`lastIpcObject.pid`,
// already read by Launchers.qml for `.class`) and is the app's MAIN
// process -- verified against Discord: pid 64937 is the Electron browser
// process that owns the Wayland connection, with the zygote/gpu/renderer
// children under it, so SIGTERM there takes the whole tree down the same
// way "Quit" in its own menu would.
Singleton {
    id: root

    // ---------------------------------------------------------------
    // the apps, and which windows they have open
    // ---------------------------------------------------------------
    //
    // Moved here from modules/Launchers.qml when this drawer arrived --
    // the chips and the drawer read the same list, and Launchers is
    // instantiated once per monitor while this is one singleton, so the
    // scan happens once instead of once per screen.

    function refresh() { Hyprland.refreshToplevels(); }

    Component.onCompleted: refresh()
    Connections {
        target: Hyprland
        function onRawEvent(event) { root.refresh(); }
    }

    // fa-brands steam / fa-brands discord -- kept on Font Awesome
    // Brands rather than moved to Phosphor: Phosphor is a generic UI
    // icon set with no product/protocol logos at all (checked -- no
    // "steam"/"discord" entries), so a real brand mark still needs the
    // one font actually built for that job. Lutris/Heroic stay real SVG
    // assets either way (no font has those logos).
    // `yOffset`: heroic.svg's shield tapers to a point at the bottom --
    // its path bounding box is measured PERFECTLY centered in the 24x24
    // viewBox (checked directly, not eyeballed), yet it still visibly
    // read as sitting low next to the others. That's an optical-
    // centering issue, not a real one: a shape whose "mass" is
    // concentrated toward one end (same idea as the icon-font optical-
    // size passes earlier) needs a small manual nudge to look centered
    // -- the mathematical center isn't the same thing as the perceived
    // one.
    // `process` is the name the app's process carries (/proc/<pid>/comm,
    // what `pgrep -x` matches), `desktop` the entry that relaunches it --
    // both for the background state further down.
    readonly property var knownApps: [
        { pattern: /steam/i, label: "Steam", icon: "", process: "steam", desktop: "steam" },
        { pattern: /lutris/i, label: "Lutris", image: "../assets/lutris.svg", process: "lutris", desktop: "net.lutris.Lutris" },
        // -2 -> -1: the icon itself shrank (14 -> 11px) since this was
        // tuned, so the same raw offset overshot -- asked for.
        { pattern: /heroic/i, label: "Heroic", image: "../assets/heroic.svg", yOffset: -1, process: "heroic", desktop: "com.heroicgameslauncher.hgl" },
        { pattern: /discord/i, label: "Discord", icon: "", process: "Discord", desktop: "discord" },
        { pattern: /vesktop/i, label: "Vesktop", icon: "", process: "vesktop", desktop: "dev.vencord.Vesktop" }
    ].concat(MusicState.app ? [MusicState.app] : [])   // the user's music player, whichever it is

    function chipFor(k, address, pid, windowCount) {
        const a = root.knownApps[k];
        return {
            label: a.label,
            icon: a.icon || "",
            image: a.image ? Qt.resolvedUrl(a.image).toString() : "",
            yOffset: a.yOffset || 0,
            address: address,
            pid: pid,
            windowCount: windowCount,
            music: a.music === true,
            // No window, but the process is still there: the app hid
            // itself on close (see the background section below).
            hidden: windowCount === 0
        };
    }

    // One chip per known app type (not per window -- if an app has
    // several windows, only the first one found is used as the focus
    // target, same "one icon per app" spirit apps.sh had, just now with
    // something real behind the icon to click on). The LATER windows are
    // not dropped entirely any more: they are counted, because the
    // actions drawer draws a real distinction between closing this one
    // window and quitting the process behind all of them.
    //
    // `pid` rides along for the same drawer -- it is the one field that
    // makes "quit" possible at all, and it costs nothing here: Hyprland
    // already reports it in the same `lastIpcObject` this reads `.class`
    // from, so no /proc walk and no pgrep.
    //
    // `image` is resolved to an absolute URL rather than left as the
    // "../assets/..." string it is written as: a relative source resolves
    // against the FILE it is evaluated in, and this one list is drawn
    // from two directories now (modules/Launchers.qml's chips and
    // modules/launcher/LauncherActions.qml's header), where the same
    // relative string would point at two different places -- one of them
    // nonexistent. Resolved here, against this file, it means the same
    // image everywhere.
    readonly property var windowed: {
        const tops = Hyprland.toplevels.values;
        const index = {};
        const out = [];
        for (let i = 0; i < tops.length; i++) {
            const t = tops[i];
            const ipc = t.lastIpcObject;
            if (!ipc || !ipc.class || t.address === "") continue;
            for (let k = 0; k < knownApps.length; k++) {
                if (!knownApps[k].pattern.test(ipc.class)) continue;
                if (index[k] !== undefined) {
                    out[index[k]].windowCount += 1;
                    break;
                }
                index[k] = out.length;
                out.push(root.chipFor(k, t.address, ipc.pid || 0, 1));
                break;
            }
        }
        return out;
    }

    // What the chips draw: the apps with a window, then the ones running
    // in the background.
    readonly property var matches: {
        const out = root.windowed.slice();
        const shown = {};
        for (let i = 0; i < out.length; i++) shown[out[i].label] = true;
        for (let k = 0; k < root.knownApps.length; k++) {
            const label = root.knownApps[k].label;
            const pid = root.background[label];
            if (pid && !shown[label]) out.push(root.chipFor(k, "", pid, 0));
        }
        return out;
    }

    // ---------------------------------------------------------------
    // apps running without a window
    // ---------------------------------------------------------------
    //
    // Asked for: Discord on SUPER+Q leaves the screen but keeps running
    // (see the header), and its chip used to leave with the window. It
    // now stays, dimmed, for as long as the process is alive, and a click
    // brings the window back. Launching the app again is how they
    // reopen a hidden window: their single-instance lock hands the launch
    // to the running process instead of starting a second one.
    //
    // `background` maps an app's label to the pid last seen behind its
    // window (a label, not an index: the music player can change the list).
    // Filled when an app's last window goes away, and from `pgrep` at
    // startup and when the list changes (an app already hidden then has
    // no window to have been seen through). Kept honest by a /proc
    // check that runs only while it holds something.
    property var background: ({})
    property var _lastWindowed: ({})

    onWindowedChanged: {
        const now = {};
        for (let i = 0; i < root.windowed.length; i++)
            now[root.windowed[i].label] = root.windowed[i].pid;
        const next = Object.assign({}, root.background);
        for (const k in root._lastWindowed) {
            if (now[k] === undefined && root._lastWindowed[k] > 0)
                next[k] = root._lastWindowed[k];
        }
        for (const k in now) delete next[k];
        root._lastWindowed = now;
        if (root._opening !== "" && now[root._opening] !== undefined) {
            root._opening = "";
            openingGivesUp.stop();
        }
        root.background = next;
    }

    readonly property bool _hasBackground: Object.keys(root.background).length > 0

    // An app quitting for real drops its window first and its process a
    // moment later, so its chip can linger dimmed for up to one interval.
    Timer {
        interval: 1500
        repeat: true
        triggeredOnStart: true
        running: root._hasBackground
        onTriggered: {
            const pids = Object.keys(root.background).map(k => String(root.background[k]));
            aliveCheck.command = ["sh", "-c", "for p; do [ -d /proc/$p ] && echo $p; done; true", "sh"].concat(pids);
            aliveCheck.running = true;
        }
    }

    Process {
        id: aliveCheck
        stdout: StdioCollector {
            onStreamFinished: {
                const alive = this.text.split("\n");
                const next = {};
                for (const k in root.background) {
                    if (alive.indexOf(String(root.background[k])) !== -1)
                        next[k] = root.background[k];
                }
                if (Object.keys(next).length !== Object.keys(root.background).length)
                    root.background = next;
            }
        }
    }

    onKnownAppsChanged: root.scan()
    // The music player started with no window after the bar, as at login:
    // no window to see it through, but it has announced itself.
    Connections {
        target: MusicState
        function onOwnChanged() { if (MusicState.own) root.scan(); }
    }
    function scan() {
        if (backgroundScan.running) root._scanAgain = true;
        else backgroundScan.running = true;
    }
    property bool _scanAgain: false

    Process {
        id: backgroundScan
        running: true
        onExited: {
            if (!root._scanAgain) return;
            root._scanAgain = false;
            backgroundScan.running = true;
        }
        command: ["sh", "-c", "for n; do p=$(pgrep -o -x \"$n\") && echo \"$n $p\"; done; true", "sh"]
            .concat(root.knownApps.map(a => a.process).filter(p => p))
        stdout: StdioCollector {
            onStreamFinished: {
                const next = Object.assign({}, root.background);
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split(" ");
                    if (parts.length !== 2) continue;
                    const a = root.knownApps.find(x => x.process === parts[0]);
                    if (a && root._lastWindowed[a.label] === undefined)
                        next[a.label] = Number(parts[1]);
                }
                root.background = next;
            }
        }
    }

    // ---------------------------------------------------------------
    // bringing an app's window up
    // ---------------------------------------------------------------

    // Hyprland matches an address only with its 0x, which Quickshell's
    // `address` leaves out: without it, focus answers "window not found"
    // and close "ok", and neither does anything.
    function selector(address) { return "address:0x" + String(address).replace(/^0x/, ""); }

    function dispatch(call) { Quickshell.execDetached(["hyprctl", "dispatch", call]); }

    // ~/.local/bin is not on the PATH Hyprland starts the bar with, and an
    // app installed there names its command bare in its desktop entry.
    // Through env: execDetached looks its program up on the bar's own PATH,
    // whatever `environment` it is given.
    function exec(command, dir) {
        Quickshell.execDetached({
            command: ["env", "PATH=" + Quickshell.env("HOME") + "/.local/bin:" + Quickshell.env("PATH")].concat(command),
            workingDirectory: dir || Quickshell.env("HOME")
        });
    }

    // Same command as the app menu's, so a Flatpak install goes through
    // its own wrapper.
    function launch(app) {
        const entry = DesktopEntries.heuristicLookup(app.desktop);
        if (entry) root.exec(entry.command, entry.workingDirectory);
        else if (app.process) root.exec([app.process.toLowerCase()]);
    }

    function windowOf(label) {
        const app = root.knownApps.find(a => a.label === label);
        return app ? Hyprland.toplevels.values.find(t => t.address !== "" && t.lastIpcObject
            && t.lastIpcObject.class && app.pattern.test(t.lastIpcObject.class)) || null : null;
    }

    // An app's window in front, wherever it was: on another workspace, set
    // aside on a special one (MusicState.toggle), or closed with the app
    // still running, in which case launching it again brings it back.
    function open(label) {
        const w = root.windowOf(label);
        if (w) {
            const at = w.lastIpcObject.workspace;
            const here = Hyprland.focusedWorkspace;
            if (at && at.name.startsWith("special:") && here)
                root.dispatch("hl.dsp.window.move({ workspace = '" + here.id
                    + "', window = '" + root.selector(w.address) + "' })");
            else
                root.dispatch("hl.dsp.focus({ window = '" + root.selector(w.address) + "' })");
            return;
        }
        const app = root.knownApps.find(a => a.label === label);
        if (!app) return;
        root._opening = label;
        openingGivesUp.restart();
        root.launch(app);
    }

    // The app whose window is awaited. One that never comes says so: a
    // click that does nothing at all left no way to tell.
    property string _opening: ""
    Timer {
        id: openingGivesUp
        interval: 10000
        onTriggered: {
            const label = root._opening;
            root._opening = "";
            if (label !== "" && !root.windowOf(label))
                Quickshell.execDetached(["notify-send", "-a", label, label + " didn't open",
                    "Quit it from the bar, then start it again."]);
        }
    }

    // ---------------------------------------------------------------
    // open / close
    // ---------------------------------------------------------------

    property bool panelOpen: false
    property var activeScreen: null

    // A COPY of the `matches` entry this panel is about, not a reference
    // into Hyprland.toplevels: that model is rebuilt wholesale on every
    // refreshToplevels(), which the Connections above fires on every IPC
    // event -- so a held reference would go stale or dangle exactly while
    // the panel is open and the user is about to act on it.
    property string label: ""
    property string icon: ""
    property string image: ""
    property int iconYOffset: 0
    property string address: ""
    property int pid: 0
    property int windowCount: 0
    property bool hidden: false
    property bool music: false

    // Set once SIGTERM has been sent, cleared on close. Drives the
    // "Force quit" row: an app that took the signal disappears from
    // Hyprland's client list within a second or two and closes this panel
    // on its own (see syncTarget below), so a target still standing after
    // `escalation` is one that ignored it.
    property bool quitSent: false
    property bool forceOffered: false
    readonly property int escalation: 4000

    function toggleFor(screen, app) {
        if (root.panelOpen && root.label === app.label
            && root.activeScreen === screen) {
            root.close();
            return;
        }
        root.openFor(screen, app);
    }

    function openFor(screen, app) {
        // Mutually exclusive with TOOLS' four drawers, same rule they
        // already apply to each other -- see NotificationState.qml. Not
        // for lack of room (this island is its own), but because TOOLS'
        // drawer band extends leftward past its row and would sit on top
        // of this one.
        NotificationState.close();
        BaliseState.close();
        PowerState.close();
        MixerState.close();
        CalendarState.close();
        ProgrammeState.close();

        root.label = app.label;
        root.icon = app.icon;
        root.image = app.image;
        root.iconYOffset = app.yOffset;
        root.address = app.address;
        root.pid = app.pid;
        root.windowCount = app.windowCount;
        root.hidden = app.hidden;
        root.music = app.music;
        root.quitSent = false;
        root.forceOffered = false;
        forceTimer.stop();

        root.activeScreen = screen;
        root.panelOpen = true;
    }

    function close() {
        root.panelOpen = false;
        root.quitSent = false;
        root.forceOffered = false;
        forceTimer.stop();
    }

    Timer {
        id: forceTimer
        interval: root.escalation
        onTriggered: root.forceOffered = true
    }

    // ---------------------------------------------------------------
    // actions
    // ---------------------------------------------------------------
    //
    // Both dispatchers go through the Lua names, not the native ones --
    // hyprland.lua configures this compositor in Lua, so `hyprctl
    // dispatch` evaluates its argument AS LUA and `focuswindow
    // address:0x...` is a parse error, not a dispatch (the full error is
    // quoted in Launchers.qml). `hl.dsp.window.close` is the same call
    // keybinds.lua's SUPER+Q makes.

    function openWindow() {
        root.open(root.label);
        root.close();
    }

    function runAction(action) {
        root.exec(["sh", "-c", action.command]);
        root.close();
    }

    function closeWindow() {
        if (root.address === "") return;
        root.dispatch("hl.dsp.window.close({ window = '" + root.selector(root.address) + "' })");
        root.close();
    }

    // SIGTERM, and deliberately NOT chained to a SIGKILL on a sleep: for
    // an Electron app TERM is the graceful path (it runs the same
    // shutdown as the app's own Quit -- settings flushed, session ended),
    // KILL is state loss. So the escalation is offered as a second,
    // explicit click if the first one visibly did nothing, rather than
    // fired behind the user's back a few seconds later.
    function quit() {
        if (root.pid <= 0) return;
        Quickshell.execDetached(["kill", "-TERM", String(root.pid)]);
        root.quitSent = true;
        root.forceOffered = false;
        forceTimer.restart();
    }

    function forceQuit() {
        if (root.pid <= 0) return;
        Quickshell.execDetached(["kill", "-KILL", String(root.pid)]);
        root.close();
    }

    // ---------------------------------------------------------------
    // staying in sync with the window that is actually there
    // ---------------------------------------------------------------
    //
    // The panel is about ONE window, and that window can go away without
    // anything here having asked for it -- the app quit from its own
    // menu, the quit above worked, another toplevel took focus. Leaving
    // the panel up with a dead address means the next click dispatches
    // at nothing (or, worse, at an address Hyprland has since reused).
    //
    // Gated on panelOpen, so this loop runs over ~5 toplevels only while
    // the drawer is actually open and costs nothing the rest of the time
    // -- the same "pay for it while it is on screen" rule PowerState's
    // GetHistory timer follows.
    //
    // Followed through `matches` rather than the raw toplevels since the
    // background state: an app whose window closes stays on the list,
    // hidden, and the panel follows it there (Focus becomes Open), then
    // back when its window returns.
    onMatchesChanged: { if (root.panelOpen) root.syncTarget(); }

    function syncTarget() {
        const m = root.matches.find(x => x.label === root.label);
        if (!m) {
            // Gone. If this is the quit landing, the panel closing IS the
            // confirmation; if the user quit by other means, there is
            // nothing left for the panel to act on either way.
            root.close();
            return;
        }
        root.address = m.address;
        root.pid = m.pid;
        root.windowCount = m.windowCount;
        root.hidden = m.hidden;
    }
}
