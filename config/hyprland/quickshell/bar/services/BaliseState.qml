pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// State + IPC for the QML rewrite of Balise's home page (WiFi/Bluetooth/
// Ethernet control-center panel, Rust backend kept -- see the project
// plan). Same service+render split as NotificationState.qml, except the
// "service" here is a real IPC client rather than an in-process
// Quickshell service binding: `Socket` (Quickshell.Io) connects straight
// to Balise's own existing Unix socket (`$XDG_RUNTIME_DIR/balise.sock`,
// see balise-src/src/paths.rs) and speaks the JSON-lines protocol that
// socket was extended to carry (balise-src/src/ipc.rs's ClientCommand/
// ServerPush) -- no new IPC mechanism invented on the Rust side, no
// D-Bus, just this socket read/written directly.
//
// Panel open/close is mutually exclusive with the notification center
// (asked for explicitly: "les deux ne peuvent pas s'empiler et soit l'un
// soit l'autre s'ouvre") -- both are drawer entries on the same
// toolsIsland now, so opening one closes the other. `import "."` (this
// file's own directory) is what makes `NotificationState` resolvable
// here without a relative `../services` path; NotificationState.qml
// does the same back to this file for the other direction.
Singleton {
    id: root

    readonly property string socketPath: Quickshell.env("XDG_RUNTIME_DIR") + "/balise.sock"

    property bool wifiEnabled: false
    property bool bluetoothEnabled: false
    property bool nightModeEnabled: false

    // Section lists (second slice, see the project plan) -- plain JS
    // arrays of plain objects straight off the daemon's own JSON, no
    // wrapping QML type: each object's fields are exactly whatever
    // `#[derive(Serialize)]` on the matching Rust struct produced
    // (snake_case keys, e.g. `is_connected`/`device_path`), read directly
    // from row delegates via `modelData.ssid` etc.
    property var wifiNetworks: []
    property var bluetoothDevices: []
    property var wiredProfiles: []
    // Detail page (third slice, see the project plan) -- only WiFi needs
    // its own fetched object; Bluetooth/Ethernet detail pages read
    // straight off their own row in the arrays above (see
    // BaliseHome.qml's detailBtDevice/detailEthProfile). Reset to null on
    // every fetch request so a stale previous SSID's details can't
    // flash before the fresh ones land.
    property var wifiDetail: null

    // ---- credential entry (fourth slice) --------------------------------
    // The SSID a connect attempt is currently in flight for, "" when idle.
    // Set optimistically the moment the command goes out rather than on a
    // daemon push: `connect()` can take up to 15s (see
    // NetworkManager::connect's own poll), and a form that doesn't
    // acknowledge the click for that long reads as broken.
    property string connectingSsid: ""
    // Last failure, as a { ssid, message } pair -- kept per-SSID so a
    // stale error from another network can't surface under this one's
    // form. Cleared on the next attempt and on success.
    property var connectError: null

    // ---- network sharing (fifth slice) -----------------------------------
    // The QR code the daemon rendered for a Share action, as
    // { ssid, qr: { size, rows }, error } -- or null while none has been
    // asked for. `qr.rows` is a list of "0101..." strings, one per module
    // row; see ServerPush::WifiShare for why the daemon sends modules and
    // not the `WIFI:` URI they were rendered from (that URI carries the
    // passphrase in clear, and it never leaves the daemon).
    //
    // Kept per-SSID for the same reason connectError is: it arrives as a
    // broadcast, and a code belonging to another network must never be
    // drawn under this one's name.
    property var wifiShare: null

    // Whether a text field is on screen and expecting keystrokes. The bar
    // is a layer-shell surface with `focusable: false` (shell.qml), which
    // means the compositor never sends it a key event at all -- so this
    // has to flip the window's own keyboard interactivity on before the
    // field can be typed into, and back off afterwards so the bar isn't
    // permanently stealing focus from real windows. Set by whoever shows
    // the field (a Binding in BaliseDetailPage.qml), read by shell.qml.
    property bool textInputActive: false

    property bool panelOpen: false
    // A page of the drawer asked for from outside (IPC: the screenshot
    // scenes); BaliseHome.qml goes there.
    signal pageRequested(string page)
    property var activeScreen: null

    function togglePanel(screen) {
        if (root.panelOpen && root.activeScreen === screen) {
            root.close();
            return;
        }
        NotificationState.close();
        // ...and the power drawer -- see NotificationState.toggleNotificationCenter.
        PowerState.close();
        // ...and the mixer.
        MixerState.close();
        // ...and the Launchers panel, which lives on its own island
        // but whose drawer band overlaps this one's -- see
        // LauncherActionsState.toggleFor.
        LauncherActionsState.close();
        CalendarState.close();
        ProgrammeState.close();
        root.activeScreen = screen;
        root.panelOpen = true;
        // The panel just became visible -- refresh right away rather
        // than waiting for the poll timer's next tick (see
        // refreshState/statusPollTimer below), same "just opened" moment
        // the old GTK app's own ClientCommand::Show used to catch.
        root.refreshState();
    }

    function close() {
        root.panelOpen = false;
        // Belt and braces alongside the Binding that normally owns this
        // (see textInputActive): the drawer can close without the page
        // holding the field ever being unloaded -- an outside click, the
        // notification center taking the island -- and a bar left
        // focusable with nothing on screen to type into would keep
        // swallowing focus from whatever the user clicked next.
        root.textInputActive = false;
    }

    function toggleWifi() { root._send({ cmd: "wifi_toggle" }); }
    function toggleBluetooth() { root._send({ cmd: "bt_toggle" }); }
    function toggleNightMode() { root._send({ cmd: "night_mode_toggle" }); }
    // Re-reads the real radio power state (see ipc.rs's own doc comment
    // on RefreshState for why this exists as its own command rather than
    // reusing ClientCommand::Show) -- fixes wifiEnabled/bluetoothEnabled
    // going stale when the radio is toggled from outside Balise entirely
    // (rfkill hotkey, GNOME quick settings, another app). Polled on an
    // interval below while the panel is open, so an external toggle is
    // reflected within a few seconds without the user having to do
    // anything.
    function refreshState() { root._send({ cmd: "refresh_state" }); }

    Timer {
        interval: 3000
        repeat: true
        running: root.panelOpen
        triggeredOnStart: false
        onTriggered: root.refreshState()
    }
    function triggerScreenshot() { root._send({ cmd: "screenshot" }); }

    // ---- section lists (second slice) -- scan/connect/disconnect.
    // WiFi takes credentials now (fourth slice, see connectWifi below),
    // so "already-existing profile only" no longer applies to it; the
    // Bluetooth half still does, since pairing needs the BlueZ agent
    // bridged to QML and that is its own pass.
    // A scan answers with its list once done: ~1.5 s for WiFi, a fixed
    // 5 s discovery window for Bluetooth (see balise-src's WifiScan/BtScan
    // handlers). Lists also arrive mid-scan (a device appearing), so a
    // list only ends `*Scanning` past the scan's minimum length; the
    // watchdog ends it if nothing comes back at all. `quiet` scans (the
    // section's 12 s auto-rescan) show nothing, or the indicator would
    // never rest.
    property bool wifiScanning: false
    property bool bluetoothScanning: false
    property real _wifiScanStart: 0
    property real _btScanStart: 0
    Timer { id: wifiScanWatchdog; interval: 6000; onTriggered: root.wifiScanning = false }
    Timer { id: btScanWatchdog; interval: 9000; onTriggered: root.bluetoothScanning = false }

    function scanWifi(quiet) {
        if (!root._send({ cmd: "wifi_scan" }) || quiet) return;
        root.wifiScanning = true;
        root._wifiScanStart = Date.now();
        wifiScanWatchdog.restart();
    }
    // `security` is the same snake_case token the daemon put in the
    // access-point list ("none"/"wpa2"/"wpa3"/"enterprise"/...), echoed
    // back so the daemon writes the right key-mgmt without re-deriving it
    // (see ClientCommand::WifiConnect). `credentials` is null for an open
    // network or a saved profile being reactivated, and otherwise the
    // object BaliseDetailPage's form built -- its keys match
    // dbus/types.rs's WifiCredentials exactly.
    function connectWifi(ssid, security, credentials) {
        const msg = { cmd: "wifi_connect", ssid: ssid };
        if (security) msg.security = security;
        if (credentials) msg.credentials = credentials;
        if (!root._send(msg)) {
            root.connectError = { ssid: ssid, message: "Balise isn't running" };
            return;
        }
        root.connectError = null;
        root.connectingSsid = ssid;
        connectWatchdog.restart();
    }
    function disconnectWifi(ssid) { root._send({ cmd: "wifi_disconnect", ssid: ssid }); }
    function scanBluetooth(quiet) {
        if (!root._send({ cmd: "bt_scan" }) || quiet) return;
        root.bluetoothScanning = true;
        root._btScanStart = Date.now();
        btScanWatchdog.restart();
    }
    // Pair + trust + connect, in one call -- the daemon does all three
    // (see run_bt_action in balise-src/src/app/mod.rs). Separate from
    // connectBluetooth because BlueZ itself separates them: Connect on a
    // device that was never paired fails, which is why the detail page
    // offers one or the other and never both.
    function pairBluetooth(path) { root._send({ cmd: "bt_pair", path: path }); }
    function connectBluetooth(path) { root._send({ cmd: "bt_connect", path: path }); }
    function disconnectBluetooth(path) { root._send({ cmd: "bt_disconnect", path: path }); }
    function connectEthernet(connectionPath, devicePath) {
        root._send({ cmd: "eth_connect", connection_path: connectionPath, device_path: devicePath });
    }
    function disconnectEthernet(devicePath) {
        root._send({ cmd: "eth_disconnect", device_path: devicePath });
    }
    // No radio to scan for wired -- just an instant re-read, called when
    // the Ethernet section is opened (there's no "Scan" affordance for
    // it, see BaliseHome.qml).
    function listEthernet() { root._send({ cmd: "eth_list" }); }

    // ---- detail page (third slice) -- read/toggle/forget for an
    // already-paired/saved endpoint only, no pairing (see the project
    // plan). Same "presentation stays dumb, this is the only place that
    // knows the wire format" split every other action above already
    // follows.
    function fetchWifiDetail(ssid) {
        root.wifiDetail = null;
        root._send({ cmd: "wifi_detail", ssid: ssid });
    }
    function forgetWifi(settingsPath) { root._send({ cmd: "wifi_forget", settings_path: settingsPath }); }
    // Asks the daemon to read this network's stored key back out and
    // render it as a QR code. Cleared first so a previous network's code
    // can't sit on screen under the new name while this one is in flight
    // -- same shape as fetchWifiDetail above.
    function shareWifi(ssid) {
        root.wifiShare = null;
        root._send({ cmd: "wifi_share", ssid: ssid });
    }
    // Drops the modules the panel is holding. Called when the user closes
    // the code and when the detail page goes away: the grid is a joinable
    // credential, so it lives exactly as long as it is on screen.
    function clearWifiShare() { root.wifiShare = null; }
    function setWifiAutoconnect(ssid, settingsPath, autoconnect) {
        root._send({ cmd: "wifi_autoconnect", ssid: ssid, settings_path: settingsPath, autoconnect: autoconnect });
    }
    function forgetBluetooth(path) { root._send({ cmd: "bt_forget", path: path }); }
    function setBluetoothTrust(path, trusted) { root._send({ cmd: "bt_trust", path: path, trusted: trusted }); }
    function setEthernetAutoconnect(connectionPath, autoconnect) {
        root._send({ cmd: "eth_autoconnect", connection_path: connectionPath, autoconnect: autoconnect });
    }

    // Display name for a `security` token (the snake_case value the
    // daemon puts in every access point and, since credential entry
    // landed, in WifiDetails too). Lives on the singleton that already
    // owns the wire vocabulary rather than being written out twice: the
    // row list and the detail page both show it, and `"wpa3_enterprise"
    // .toUpperCase()` -- what the row used to do to whatever arrived --
    // is not a thing to put in front of a person.
    //
    // This is pure formatting, not an action: BaliseNetworkRow.qml stays
    // presentation-only in the sense its own header means (it triggers
    // nothing, it emits a signal and lets the consumer act).
    function securityLabel(token) {
        switch (String(token || "")) {
        case "none": return "Open";
        case "wep": return "WEP";
        case "wpa": return "WPA";
        case "wpa2": return "WPA2";
        case "wpa3": return "WPA3";
        case "enterprise": return "Enterprise";
        case "wpa3_enterprise": return "WPA3-Enterprise";
        default: return "Secured";
        }
    }

    // Returns whether the command actually went out -- callers that put
    // the UI into a pending state (connectWifi) need to know, otherwise a
    // send dropped because the daemon is down leaves a spinner running
    // against a reply that will never come.
    // Returns whether the command actually went out -- callers that put
    // the UI into a pending state (connectWifi) need to know, otherwise a
    // send dropped because the daemon is down leaves a spinner running
    // against a reply that will never come.
    function _send(obj) {
        const sock = socketLoader.item;
        if (!sock || !sock.connected) return false;
        sock.write(JSON.stringify(obj) + "\n");
        sock.flush();
        return true;
    }

    // Whether the daemon is actually reachable right now. Everything that
    // sends goes through `_send`, which checks this -- so when it is
    // false, every toggle/scan/connect in this file silently does nothing.
    // That is the failure mode this whole Loader dance exists to prevent.
    readonly property bool daemonConnected: socketLoader.item ? socketLoader.item.connected : false

    onDaemonConnectedChanged: {
        // Freshly (re)connected -- pull the real radio state in at once,
        // rather than leaving the tiles showing whatever they were last
        // told, which after a failed cold start is nothing at all.
        if (root.daemonConnected) root.refreshState();
    }

    // The Socket lives inside a Loader so it can be DESTROYED AND REBUILT,
    // which is the only way to reconnect it.
    //
    // Quickshell's Socket cannot be revived in place: once a connection
    // attempt has failed, or the peer has gone away, writing
    // `connected = true` again does nothing at all -- no retry, no error,
    // no connectionStateChanged. Verified on an isolated probe against a
    // Unix socket that appeared only after the shell had already failed
    // to reach it: re-asserting `true` every 700ms never connected (and
    // neither did dropping it to `false` first, on its own event-loop
    // turn); recreating the Socket object connected on the very next
    // tick, and the server saw the client arrive.
    //
    // This mattered in practice, not in theory. The bar starts before
    // balise.service (that unit has its own `ExecStartPre=sleep 3`), so
    // the first attempt on a cold boot ALWAYS fails. The previous code
    // retried by writing `connected = true` from a one-shot timer re-armed
    // out of `onConnectionStateChanged` -- two independent reasons for it
    // to never recover, and after a reboot it didn't: exactly one
    // `ServerNotFoundError` in the bar's log and a shell that had been
    // disconnected ever since, with every WiFi/Bluetooth toggle silently
    // doing nothing.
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

    // Repeating, and driven by a binding on the connection state rather
    // than by a signal -- it cannot get wedged whatever the Socket did or
    // did not emit. Stops on its own the moment a rebuild connects.
    Timer {
        id: reconnectTimer
        interval: 2000
        repeat: true
        running: !root.daemonConnected
        onTriggered: {
            socketLoader.active = false;
            socketLoader.active = true;
        }
    }

    // Assigns only when the payload actually differs. These three arrays
    // back ListViews whose model is a plain JS array, and reassigning one
    // resets that model wholesale -- every delegate destroyed and rebuilt,
    // scroll position and any running transition with it.
    //
    // That did not matter while the lists only arrived on an explicit
    // scan. It does now: RefreshState re-broadcasts all three, and
    // BaliseState polls it every 3s while the drawer is open, so an
    // unguarded assignment would rebuild the WiFi list under the user
    // twenty times a minute while they are reading it. Comparing first
    // means a poll that finds nothing changed costs one string compare and
    // touches no binding at all -- and it retroactively calms the 12s
    // section rescan too.
    function _assignList(prop, value) {
        const next = value || [];
        if (JSON.stringify(root[prop]) === JSON.stringify(next)) return;
        root[prop] = next;
    }

    function _handleLine(line) {
        const trimmed = line.trim();
        if (trimmed === "") return;
        let msg;
        try {
            msg = JSON.parse(trimmed);
        } catch (e) {
            return;   // a command ack or a line split oddly -- ignore
        }
        if (msg.type === "state") {
            root.wifiEnabled = !!(msg.wifi && msg.wifi.enabled);
            root.bluetoothEnabled = !!(msg.bluetooth && msg.bluetooth.enabled);
            root.nightModeEnabled = !!(msg.night_mode && msg.night_mode.active);
        } else if (msg.type === "wifi_list") {
            root._assignList("wifiNetworks", msg.access_points);
            if (Date.now() - root._wifiScanStart >= 1200) root.wifiScanning = false;
        } else if (msg.type === "bluetooth_list") {
            root._assignList("bluetoothDevices", msg.devices);
            if (Date.now() - root._btScanStart >= 4800) root.bluetoothScanning = false;
        } else if (msg.type === "wired_list") {
            root._assignList("wiredProfiles", msg.profiles);
        } else if (msg.type === "wifi_detail") {
            root.wifiDetail = msg.details || null;
        } else if (msg.type === "wifi_share") {
            root.wifiShare = msg;
        } else if (msg.type === "wifi_connect_result") {
            // Ignored unless it's the attempt currently on screen: this is
            // a broadcast, so a connect the user started, backed out of,
            // and replaced with another one would otherwise land its late
            // failure under the newer network's form.
            if (root.connectingSsid !== "" && msg.ssid !== root.connectingSsid) return;
            connectWatchdog.stop();
            root.connectingSsid = "";
            root.connectError = msg.ok ? null : { ssid: msg.ssid, message: msg.error || "Connection failed" };
        }
    }

    // A connect attempt can take up to 15s daemon-side (see
    // NetworkManager::connect's own poll), and nothing clears
    // `connectingSsid` if the daemon dies mid-attempt. This is the floor
    // under that, slightly past the daemon's own ceiling. Driven
    // imperatively (restart/stop) rather than by a `running:` binding, so
    // that a second attempt started while the first is still in flight
    // resets the countdown instead of inheriting what's left of it.
    Timer {
        id: connectWatchdog
        interval: 20000
        repeat: false
        onTriggered: {
            root.connectError = { ssid: root.connectingSsid, message: "Balise didn't answer. Try again." };
            root.connectingSsid = "";
        }
    }
}
