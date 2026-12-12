pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// External screens over DDC/CI, through the `lueur` daemon
// (config/hyprland/lueur-src): its socket at $XDG_RUNTIME_DIR/lueur.sock
// speaks JSON lines, same shape as Manette's and Balise's.
//
// The daemon owns the screens' I²C buses and writes only the last value
// still waiting, so a slider can send every step: what it shows meanwhile
// is its own value (`pending`), until the daemon confirms or the drag ends.
// Nothing here polls: the list comes on connect, after a screen is plugged
// or unplugged, and on `refresh()` (Balise calls it as it opens, since the
// screen's own buttons change values without telling anyone).
Singleton {
    id: root

    readonly property string socketPath: Quickshell.env("XDG_RUNTIME_DIR") + "/lueur.sock"

    // [{ id, name, connector, brightness, contrast, presets, preset,
    //    inputs, input, warmth, canPowerOff }], as the daemon describes them.
    property var displays: []
    readonly property bool daemonConnected: socketLoader.item ? socketLoader.item.connected : false

    // The screen on a Hyprland connector ("DP-2"), or null. In demo mode
    // (the screenshot scenes), the same made-up screen on every connector.
    function displayOn(connector) {
        if (DemoState.active) return root.demoDisplay;
        for (let i = 0; i < root.displays.length; i++) {
            if (root.displays[i].connector === connector) return root.displays[i];
        }
        return null;
    }

    property var demoDisplay: ({
        id: "demo", name: "Monitor", connector: "", brightness: 70, contrast: 100,
        presets: ["6500 K", "9300 K", "User 1", "User 2"], preset: "6500 K",
        inputs: [], input: "", warmth: 20, canPowerOff: true
    })

    function set(id, feature, value) {
        if (DemoState.active) {
            const d = Object.assign({}, root.demoDisplay);
            if (feature !== "power") d[feature] = value;
            root.demoDisplay = d;
            return;
        }
        root._pending[id + "/" + feature] = value;
        root._patch(id, feature, value);
        root._send({ cmd: "set", id: id, feature: feature, value: value });
    }

    // The value last asked for, per screen and setting, until the daemon
    // confirms that very value: the confirmations of earlier steps of a
    // drag arrive while the slider is already further on, and must not
    // pull it back.
    property var _pending: ({})
    function refresh() { root._send({ cmd: "refresh" }); }

    // The last error, for the page that caused it: { id, feature, error }.
    property var lastError: null

    function _patch(id, feature, value) {
        const list = root.displays.slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i].id !== id) continue;
            const d = Object.assign({}, list[i]);
            d[feature] = value;
            list[i] = d;
            root.displays = list;
            return;
        }
    }

    function _handleLine(line) {
        let msg;
        try { msg = JSON.parse(line); } catch (e) { return; }
        if (msg.event === "displays") {
            root._pending = {};
            root.displays = msg.displays || [];
        } else if (msg.event === "changed") {
            const key = msg.id + "/" + msg.feature;
            if (key in root._pending) {
                if (root._pending[key] !== msg.value) return;
                delete root._pending[key];
            }
            if (msg.feature !== "power") root._patch(msg.id, msg.feature, msg.value);
        } else if (msg.event === "error") {
            delete root._pending[msg.id + "/" + msg.feature];
            root.lastError = msg;
            // What the screen holds is no longer what the bar showed.
            root.refresh();
        }
    }

    function _send(obj) {
        const sock = socketLoader.item;
        if (!sock || !sock.connected) return false;
        sock.write(JSON.stringify(obj) + "\n");
        sock.flush();
        return true;
    }

    onDaemonConnectedChanged: if (!root.daemonConnected) root.displays = []

    // Rebuilt rather than reconnected, for the reason BaliseState.qml gives:
    // a Quickshell Socket never comes back once it has failed.
    Loader {
        id: socketLoader
        active: true
        sourceComponent: Component {
            Socket {
                path: root.socketPath
                connected: true
                parser: SplitParser {
                    splitMarker: "\n"
                    onRead: (line) => root._handleLine(line)
                }
            }
        }
    }

    // Backs off to a try every 30s, so a machine without the daemon pays
    // next to nothing for looking.
    Timer {
        property int tries: 0
        interval: Math.min(30000, 2000 * Math.pow(2, Math.min(tries, 4)))
        repeat: true
        running: !root.daemonConnected
        onRunningChanged: if (!running) tries = 0
        onTriggered: {
            tries++;
            socketLoader.active = false;
            socketLoader.active = true;
        }
    }
}
