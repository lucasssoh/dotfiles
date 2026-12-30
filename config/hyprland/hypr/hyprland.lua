-- ============================================================
-- hyprland.lua — Entry point of the Hyprland configuration
-- ============================================================
-- Loads the palette, environment variables, autostart, then the
-- submodules (monitors / windowrules / keybinds) at the end of the file.
-- ============================================================

-- ============================================================
-- ENVIRONMENT
-- ============================================================
-- Variables needed for consistent Wayland behavior across toolkits
-- (Qt, GTK, SDL, Clutter) and historically X11 applications.
hl.env("XCURSOR_SIZE",          "48")
hl.env("XCURSOR_THEME",         "ComixCursors-White")
hl.env("QT_QPA_PLATFORM",       "wayland")
hl.env("QT_QPA_PLATFORMTHEME",  "qt6ct")
hl.env("GDK_BACKEND",           "wayland,x11")
hl.env("SDL_VIDEODRIVER",       "wayland")
hl.env("CLUTTER_BACKEND",       "wayland")
hl.env("XDG_CURRENT_DESKTOP",   "Hyprland")
hl.env("XDG_SESSION_TYPE",      "wayland")
hl.env("XDG_SESSION_DESKTOP",   "Hyprland")
hl.env("MOZ_ENABLE_WAYLAND",    "1")
-- ssh and git ask for passphrases on the bar's password card (Sésame,
-- see systemd/sesame.service), with the command that asks, even from a
-- terminal. No ssh-agent keeps the key: every push asks.
hl.env("SSH_ASKPASS",           (os.getenv("HOME") or "") .. "/.local/bin/sesame-askpass")
hl.env("SSH_ASKPASS_REQUIRE",   "prefer")

-- ============================================================
-- SOURCES
-- ============================================================
local colors = require("colors")

-- ============================================================
-- AUTOSTART (Lua event syntax, Hyprland 0.55+)
-- ============================================================
hl.on("hyprland.start", function()
    -- Propagates session variables to D-Bus/systemd: required for XDG
    -- portals (screen sharing, file picker...) to work correctly under
    -- Wayland.
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")

    -- Imports the session into systemd --user: required for services
    -- declared WantedBy=graphical-session.target to start.
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    -- NB: `systemctl --user start graphical-session.target` isn't enough
    -- on this session: the target has RefuseManualStart=yes (see
    -- /usr/lib/systemd/user/graphical-session.target) and loginctl doesn't
    -- classify this session as "graphical" (Type=unspecified /
    -- Class=manager), so the target never activates automatically.
    -- Consequence: every WantedBy=graphical-session.target service (e.g.
    -- balise.service) must be started explicitly below instead of relying
    -- on the target's activation.
    --
    -- xdg-desktop-portal.service is hit even worse: its unit has an
    -- outright `Requisite=graphical-session.target` (not just
    -- WantedBy=), so even an explicit `systemctl --user start` refuses it
    -- as long as the target isn't active (see
    -- /usr/lib/systemd/user/xdg-desktop-portal.service). Observed symptom:
    -- every GTK/GDK call to XDG portals fails with "Could not activate
    -- remote peer 'org.freedesktop.portal.Desktop': startup job failed",
    -- and some GTK4 file pickers (e.g. satty's "Save as") that depend on
    -- it to list some folders fail with a display error. Workaround:
    -- launch the binary directly (like the other daemons in this block),
    -- simply bypassing the blocked systemd service -- it registers itself
    -- on the D-Bus at startup, no need for service activation.
    hl.exec_cmd("/usr/libexec/xdg-desktop-portal")

    -- Session services and daemons
    -- Sésame: the session's polkit agent, and the daemon behind the bar's
    -- password card for ssh, git and gpg too (systemd/sesame.service).
    -- Started here for the same graphical-session.target reason as Balise.
    hl.exec_cmd("systemctl --user start sesame.service")
    -- Pouls, the system figures behind the bar (systemd/pouls.service),
    -- before the bar so its first connect finds the socket.
    hl.exec_cmd("systemctl --user start pouls.service")
    -- The bar (see quickshell/bar/). Notifications (history, DND, mpris controls) are native to
    -- quickshell now (see quickshell/bar/services/NotificationState.qml)
    -- -- no separate daemon to start here any more. Used to be swaync,
    -- which replaced dunst for the same reason quickshell replaced
    -- waybar: one process claiming org.freedesktop.Notifications
    -- instead of two competing for it.
    -- Started by the workspace-manager.sh line below, once workspaces
    -- 1-10 exist on their screens (see there).
    -- hypridle: enabled now that every listener routes through
    -- scripts/idle-action.sh, which no-ops on mains. That is what used to
    -- make it unusable here -- docked and plugged in all day, a 5-minute
    -- lock and a 30-minute suspend were pure annoyance, so the daemon was
    -- left off and with it the biggest battery lever a laptop has. On AC
    -- the behaviour is now byte-for-byte the old "disabled" one; on
    -- battery the full dim/lock/dpms/suspend ladder runs.
    hl.exec_cmd("hypridle")
    -- Follows the power source with the CPU power profile.
    -- power-profiles-daemon does NOT do this by itself (verified on 0.30:
    -- it only degrades `performance`, it never selects `power-saver`).
    hl.exec_cmd("bash ~/.config/hypr/scripts/power-profile.sh")
    -- Restores the previous session's wallpaper, then watches the
    -- thumbnail cache in the background.
    hl.exec_cmd("~/.config/hypr/scripts/restore_wallpaper.sh")
    hl.exec_cmd("bash ~/.config/hypr/scripts/wallpaper-cache-watcher.sh")
    -- Swaps a light/dark wallpaper pair when the colour scheme changes.
    hl.exec_cmd("~/.config/hypr/scripts/wallpaper-follow-scheme")
    -- Forces the combo jack back to the headset mic port -- wireplumber
    -- otherwise picks the internal mic on every boot (higher static
    -- priority, no jack-sensing on either port). See the script for the
    -- full story.
    hl.exec_cmd("bash ~/.config/hypr/scripts/restore-mic-port.sh")
    -- Clipboard history
    hl.exec_cmd("wl-paste --watch cliphist store")
    -- The user's music player, with no window, when music.json says how.
    hl.exec_cmd("python3 ~/.config/hypr/scripts/music.py start")
    -- The file manager's service, for other applications' "Open
    -- location" and a window at once on Super+E: Nautilus, or Nemo when it
    -- is the default for folders; nothing for another file manager. Nemo
    -- takes --no-default-window, the flag of its own D-Bus service files:
    -- it does not know --gapplication-service and exits on it ("Option
    -- inconnue").
    hl.exec_cmd([[case "$(xdg-mime query default inode/directory)" in nemo*) exec nemo --no-default-window ;; org.gnome.Nautilus*|"") command -v nautilus >/dev/null && exec nautilus --gapplication-service ;; esac]])

    -- Fixed workspaces 1-10, set at runtime via hyprctl eval -- not
    -- persisted in a Lua file, so they must be replayed on every startup
    -- (and on config.reloaded / monitor.added / monitor.removed below).
    -- The bar starts only once this has run (~0.2 s): Quickshell reads
    -- the full workspace list once, when it connects, and afterwards only
    -- adds a workspace on its creation event or a visit. Launched side by
    -- side, the bar could connect mid-creation and show workspace 1
    -- alone (or 1 and 6 on two screens) until each one was visited.
    -- `;`, not `&&`: a failing script still gets a bar.
    hl.exec_cmd("bash -c 'bash ~/.config/hypr/scripts/workspace-manager.sh; exec bash ~/.config/hypr/scripts/restart-quickshell-bar.sh'")
    -- Applies scale.json, monitor-layout.json, display-layout.json and
    -- hdr-state.json as soon as one is saved (inotify, no polling).
    hl.exec_cmd("bash ~/.config/hypr/scripts/display-watch.sh")

    -- Balise BACKEND only. The Rust crate in balise-src/ (built by
    -- install.sh) is now two separable things, and this starts just the
    -- first:
    --   * `balise daemon` -- the NetworkManager/BlueZ logic, exposing a
    --     Unix socket at $XDG_RUNTIME_DIR/balise.sock. This is what runs.
    --   * `balise toggle|show|hide` -- the original GTK4 window. LEGACY:
    --     nothing in the session opens it any more, it is only reachable
    --     by typing the command by hand.
    --
    -- The panel you actually see is QML, inside the bar: the bar button
    -- calls BaliseState.togglePanel() (quickshell/bar/modules/
    -- BaliseButton.qml), which renders quickshell/bar/modules/balise/ and
    -- talks to the socket above directly (services/BaliseState.qml). So
    -- the daemon has no UI of its own in this session.
    --
    -- Via a systemd --user service (see systemd/balise.service,
    -- ExecStartPre sleep 3 + Restart=on-failure) rather than directly, for
    -- the delay and the automatic restart. Started explicitly here rather
    -- than via WantedBy=graphical-session.target, for the same reason as
    -- above (this target never activates on its own on this session).
    hl.exec_cmd("systemctl --user start balise.service")
    -- Manette, the gamepad daemon behind the bar's controller popup: the
    -- same target problem, so started here too (systemd/manette.service).
    hl.exec_cmd("systemctl --user start manette.service")

    hl.exec_cmd("systemctl --user start programme.service")
    -- balise-autoclose.sh is NOT started here any more. It ran `balise
    -- hide` on every activewindow event, and that acts ONLY on the legacy
    -- GTK window, which nothing opens -- so it was a permanent socat +
    -- read loop with no effect on anything on screen. The QML panel is
    -- dismissed by shell.qml's own Hyprland raw-event listener instead
    -- (the keybindsDismissEvents list: openwindow/closewindow/workspace/
    -- movewindow/fullscreen/..., shared with the notification drawer and
    -- the keybinds sheet). Note that list deliberately EXCLUDES
    -- `activewindow`: raw focus changes would close the panel just from
    -- focus-follows-mouse drifting over another window. So clicking on
    -- another window does not close it -- opening/closing one, or
    -- changing workspace, does. The script stays in scripts/ for whoever
    -- still opens the GTK window by hand.
end)

-- A `hyprctl reload` reloads the static Lua files and clears rules set at
-- runtime (workspace_rule, monitor tuning) -- replayed here so the 10
-- fixed workspaces survive a reload.
hl.on("config.reloaded", function()
    hl.exec_cmd("bash ~/.config/hypr/scripts/workspace-manager.sh")
end)

-- External monitor plugged or unplugged: reassigns workspaces 1-10 by
-- role (internal/external) without needing a hyprctl reload.
hl.on("monitor.added", function()
    hl.exec_cmd("bash ~/.config/hypr/scripts/workspace-manager.sh")
    -- The new screen's size gets its fitted wallpapers. The watcher used to
    -- listen to the event socket for this itself, through socat.
    hl.exec_cmd("bash ~/.config/hypr/scripts/wallpaper-cache-watcher.sh --once")
end)

hl.on("monitor.removed", function()
    hl.exec_cmd("bash ~/.config/hypr/scripts/workspace-manager.sh")
end)

-- ============================================================
-- INPUT
-- ============================================================
hl.config({
    input = {
        kb_layout  = "fr",
        kb_variant = "azerty",
        follow_mouse = 1,
        repeat_rate = 45,
        repeat_delay = 200,
        sensitivity  = 0.3,
        touchpad = {
            natural_scroll       = true,
            tap_to_click         = true,
            disable_while_typing = true,
            scroll_factor        = 0.3,
        },
    },
})

-- 3-finger horizontal swipe to navigate between workspaces (trackpad)
hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})

-- ============================================================
-- WINDOW BORDERS — cartoon look
-- ============================================================
-- The shell's theme lives in ~/.config/hypr/shell-theme.json (read live by
-- Quickshell). Hyprland reads it here at config load: cartoon windows
-- wear an ink outline and no shadow. The default look keeps its glass
-- gradient and soft halo below.
local cartoon_borders = false
-- A cartoon theme whose geometry says "corners": "cut" cuts the windows'
-- corners at 45° (rounding_power 1), like the shell's (ShellTheme.cut).
local cut_corners = false
local hypr_dir = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") or "") .. "/.config") .. "/hypr/"
local theme_handle = io.open(hypr_dir .. "shell-theme.json", "r")
if theme_handle then
    local raw = theme_handle:read("*a") or ""
    theme_handle:close()
    cartoon_borders = raw:find('"style"%s*:%s*"cartoon"') ~= nil
    local id = raw:match('"theme"%s*:%s*"([%w_-]+)"') or "coucou"
    local theme = cartoon_borders and io.open(hypr_dir .. "themes/" .. id .. ".json", "r")
    if theme then
        cut_corners = (theme:read("*a") or ""):find('"corners"%s*:%s*"cut"') ~= nil
        theme:close()
    end
end

-- In cartoon the outline is the only cue: a lighter grey on a dark desktop,
-- plain black on a light one, and a softer version of it for idle windows.
-- No shadow at all — the default look keeps its glass halo below.
local dark_session = true
local mode_handle = io.popen("gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null")
if mode_handle then
    local out = mode_handle:read("*a") or ""
    mode_handle:close()
    dark_session = out:find("prefer%-dark") ~= nil
end
-- Cartoon: inactive windows in pure black ink, a colour the themes almost
-- never use. The focused one takes the theme's accent, toned down, which
-- the bar sends once it is up (shell.qml, windowThemeApply); until then a
-- neutral grey stands in.
local cartoon_active = dark_session and "rgba(4D4D4DFF)" or "rgba(6E6E73FF)"
local cartoon_inactive = "rgba(000000FF)"

-- A number bar.json mirrors into ~/.config/hypr/<name> (see
-- scripts/restart-quickshell-bar.sh), or `default` before it has run.
local function bar_setting(name, default, max)
    local path = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") or "") .. "/.config")
        .. "/hypr/" .. name
    local handle = io.open(path, "r")
    if not handle then return default end
    local saved = tonumber((handle:read("*l") or ""):match("^%s*(%d+)%s*$"))
    handle:close()
    return (saved and saved >= 0 and saved <= max) and saved or default
end

-- The gap round every window, the same on all four sides: bar.json's
-- `gap`. The shell's curves are concentric with the windows' through it.
local edge_gap = bar_setting("bar-gap", 7, 24)

-- ============================================================
-- GENERAL
-- ============================================================
hl.config({
    general = {
        gaps_in          = 1,
        -- 0 on right/left so tiled windows sit flush against the screen's
        -- left/right edges, same as the quickshell bar itself (see
        -- quickshell/bar/shell.qml's PanelWindow margins: 0). Top/bottom
        -- unchanged at 6. (css_gap wants a table with top/right/bottom/
        -- left fields on this build, not a CSS-shorthand string -- that
        -- was tried first and rejected: "css_gap type requires an integer
        -- or a table with optional 'top','right','bottom','left' fields".)
        gaps_out         = { top = edge_gap, right = edge_gap, bottom = edge_gap, left = edge_gap },
        border_size      = 3,
        col = {
            -- Convex/"bombé" bevel, not a flat colored strip: a single
            -- light source top-left, the border reading as a rounded,
            -- slightly domed edge catching that light rather than a flat
            -- ring. No shape change involved (still rounding=10,
            -- border_size=2 below -- squircle geometry was already looked
            -- at and shelved for cost, see git history) -- purely a 5-stop
            -- greyscale ramp doing the work: bright highlight where the
            -- curve is closest to the light, fading through the bar's own
            -- text/subtle/muted/overlay/background tokens (colors.lua) down
            -- to near-invisible where the curve rolls away into shadow.
            -- Deliberately monochrome (no accent hue any more) -- color
            -- would read as decoration, grey/white/transparent alone is
            -- what actually sells "curved surface, lit from one side".
            --
            -- Angle convention verified against Hyprland's own gradient
            -- shader (progress = y*sin(angle) + x*(1-sin(angle)), 0<=angle
            -- <=90 branch), not assumed: at angle=45 progress=0 (first
            -- color below) sits at the top-left corner, progress=1 (last
            -- color) at bottom-right -- confirmed empirically too (grim
            -- crops of all 4 corners before touching this).
            active_border = {
                -- colors = {
                --     "rgba(f5f5fABF)",  -- text, ~75% alpha -- the highlight tip, top-left
                --     "rgba(8E8E9373)",  -- subtle, ~45% alpha -- shoulder of the curve
                --     "rgba(63636647)",  -- muted,  ~28% alpha -- the curve's terminator/mid-tone
                --     "rgba(3A3A3C26)",  -- overlay, ~15% alpha -- entering shadow
                --     "rgba(1C1C1E0F)",  -- background, ~6% alpha -- deep shadow, bottom-right
                -- },
                -- Cartoon: a flat ink outline tinted by the colourway's
                -- accent; default: the bevel ramp above.
                colors = cartoon_borders and {
                    cartoon_active, cartoon_active, cartoon_active
                } or {
                    "rgba(40, 40, 40, 0.5)",
                    "rgba(20, 20, 20, 0.5)",
                    "rgba(170, 170, 170, 0.5)",
                },
                angle = 270,
            },
            -- Fully transparent, deliberately: the active-window glass
            -- border is the ONLY visual cue for focus -- no dimming, no
            -- opacity drop on inactive windows (inactive_opacity/dim_inactive
            -- below are both off), so an inactive rim would just compete
            -- with that single signal instead of reinforcing it.
            inactive_border = cartoon_borders and cartoon_inactive or "rgba(3E3E3300)",

        },
        layout           = "dwindle",
        resize_on_border = true,
    },
})

-- ============================================================
-- DECORATION
-- ============================================================
-- One radius for the bar and the windows: bar.json's `radius` is mirrored
-- into bar-radius by scripts/restart-quickshell-bar.sh (which also applies
-- it live on every save). Read it here so a Hyprland reload keeps it; the
-- default matches bar.json's before that script has run once.
local rounding = bar_setting("bar-radius", 36, 64)

hl.config({
    decoration = {
        -- The bar's concave corners, the convex blocks and the screen
        -- corners all take bar.json's radius too: the glass border's
        -- gradient reads as a curved edge, not a square outline.
        rounding = rounding,
        rounding_power = cut_corners and 1.0 or 2.0,
        -- Enabled, unlike this file's history: the earlier "not worth the
        -- regression risk" reasoning was specifically about the BAR --
        -- always on screen, aboveWindows, composited over fullscreen HDR
        -- content continuously for the whole session. This global switch
        -- alone doesn't blur anything by default though (no window/layer
        -- opts in just because this is true) -- actual blur only happens
        -- where explicitly requested:
        --   - layerrule blur for Roue and Prisme (see windowrules.lua) --
        --     on-demand, visible for seconds at a time, not the whole
        --     session, so nowhere near the bar's cost profile. The
        --     notification center used to be in this bullet too
        --     (swaync-control-center) -- gone along with swaync itself,
        --     its quickshell replacement closes via HyprlandFocusGrab
        --     instead of an oversized click-catching surface, so it
        --     never needed this hack in the first place.
        --   - windows with an opacity override below 1.0 (Pavucontrol --
        --     see windowrules.lua) pick up a blurred backdrop as a side
        --     effect of already being translucent. Minor and arguably a
        --     nice bonus, not a new risk on its own.
        -- Layer surfaces need an explicit layerrule to opt in at all, so
        -- the bar (quickshell layer) is safe by simply never getting one,
        -- not by an explicit opt-out. Real windows are the opt-out case:
        -- gamescope and the Rockstar Games Launcher already carry an
        -- explicit no_blur in windowrules.lua, set well before this was
        -- ever turned on, for exactly this kind of situation.
        -- On since the drawers turned to glass (dark mode): the bar asks
        -- for blur behind exactly its open drawer panes, through
        -- ext-background-effect (quickshell/bar/shell.qml's
        -- BackgroundEffect), never behind the band. Nothing is blurred
        -- while the drawers are shut, and a static background is blurred
        -- once and cached: measured on this machine, +0.16 W at worst,
        -- with a 60 fps video behind a drawer left open.
        --
        -- These are the dark mode's settings, the ones the session starts
        -- with; the bar pushes the light mode's ("Lait": lifted, greyer)
        -- whenever the desktop flips, see DrawerTheme's glass block and
        -- shell.qml's GLASS TONE. Blur settings are global, so Roue, Prisme
        -- and Pavucontrol follow them too.
        --
        -- The drawers are bare glass (no tint of their own), so the dark
        -- look keeps the colour of what is behind: dimmed only slightly
        -- (brightness), at full contrast, its colours pushed (vibrancy).
        -- The text holds on the drawers' veiled cards; a dark veil over
        -- the whole pane read as a grey slab.
        blur = {
            enabled           = true,
            -- About size × 2^passes wide: 16 px. Past readable: a page's
            -- text behind a drawer shows as shapes, and the wallpaper
            -- behind a Glass app keeps its forms and colours but no grain.
            -- A third pass rather than a wider step: smoother, and a pass
            -- at half the resolution of the last costs little. One pass at
            -- the same width looked grainy. shell.qml's glassSize and
            -- glassPasses push the same at rest.
            size              = 2,
            passes            = 3,
            new_optimizations = true,
            xray              = false,
            ignore_opacity    = false,
            -- The dark mode's tone; shell.qml pushes each mode's at once.
            brightness        = 0.82,
            contrast          = 1.0,
            vibrancy          = 1.0,
            vibrancy_darkness = 0.0,
            -- The blur follows the surface's opacity: it fades in and out
            -- with Prisme or a drawer instead of popping in at full strength.
            proportional      = true,
        },
        shadow = {
            enabled      = not cartoon_borders,
            -- No shadow in cartoon: the outline alone shows focus. The
            -- default look keeps its soft halo.
            range        = 50,
            render_power = 4,
            color        = "rgba(0,0,0,0.4)",
            offset       = "0 0",
            color_inactive = "rgba(0,0,0,0)",
        },
        inactive_opacity = 1,
        active_opacity   = 1,
        dim_inactive     = false,
        dim_strength     = 0.35,
    },
})

-- ============================================================
-- CURVES — Bézier curves reused by the animations below
-- ============================================================
hl.curve("smooth", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.05} } })
hl.curve("linear", { type = "bezier", points = { {0.0, 0.0}, {1.0, 1.0} } })
hl.curve("snap",   { type = "bezier", points = { {0.2, 1.0}, {0.2, 1.0} } })
-- The window open/close curve. Deliberately NOT `smooth`: `smooth`'s
-- second control point sits at y = 1.05, so it overshoots its target.
-- On a slide that overshoot is invisible (a few px past the edge), but
-- on a scale it means the window grows past its tile and snaps back --
-- which reads as a glitch, not as a pop. This one decelerates hard and
-- lands exactly on 1.0: the window fills its tile and stops there.
hl.curve("zoom",   { type = "bezier", points = { {0.16, 1.0}, {0.3, 1.0} } })

-- ============================================================
-- ANIMATIONS
-- ============================================================
-- `speed` is in ds -- one unit is ~100 ms. Verified on this build rather
-- than taken from the docs: speed = 30 on `windows` made a window-open
-- take a measured ~2 s to settle, so 4 really was 400 ms per transition.
--
-- Every leaf that matters is set EXPLICITLY below, on purpose. Hyprland
-- resolves an unset leaf through its parent up to `global`, and `global`
-- ships at 8 (800 ms) -- which is what `border` and `layers` were
-- silently running at:
--   - `border` is the focus transition, and since inactive_border is
--     fully transparent (see general:col above) that fade IS the entire
--     focus cue. At 800 ms, focus visibly lagged the keystroke.
--   - `layers` covers every layer-shell surface: fuzzel, the quickshell
--     bar, the notification center. All of them were fading in over
--     most of a second.
-- Setting each leaf by hand also means this block no longer depends on
-- being right about Hyprland's parent tree.
--
-- Nothing is disabled: every animation that existed still exists, with
-- the same curves and styles. They are just no longer slow.
hl.animation({ leaf = "global", enabled = true, speed = 3, bezier = "smooth" })

-- `popin 0%` instead of `slide`: the window is born as a point at the
-- CENTER of the tile it is about to occupy and scales up from there
-- until it exactly fills that tile. `slide` made every window fly in
-- from the nearest screen edge, which on a tiling layout meant the
-- direction changed depending on where the tile happened to land. The
-- 0% is the starting size -- anything higher pops in already partly
-- grown, which loses the "from a single point" reading.
hl.animation({ leaf = "windows", enabled = true, speed = 2.5, bezier = "zoom", style = "popin 0%" })

-- Closing is not a transition the eye needs to follow -- the window is
-- going away -- so it runs faster than opening. This is where most of
-- the "instant" feeling comes from when closing a burst of windows.
-- Same `popin 0%`, run backwards: the window collapses back into the
-- point it grew from, so open and close are one gesture reversed.
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.8, bezier = "zoom", style = "popin 0%" })

-- Fade (open/close, opacity change)
hl.animation({ leaf = "fade", enabled = true, speed = 2, bezier = "smooth" })

hl.animation({ leaf = "workspaces", enabled = true, speed = 2.5, bezier = "snap", style = "slide" })

-- Layer surfaces: fuzzel, the bar, the notification center. These are
-- summoned on demand and dismissed immediately -- a long fade here reads
-- as the launcher being slow to open, never as elegance.
hl.animation({ leaf = "layers", enabled = true, speed = 2, bezier = "smooth" })

-- The one leaf that IS disabled. `monitorAdded` zooms the whole output in
-- when a monitor appears -- which includes the first frame of every
-- session. Left unset it inherited `global` (300 ms of `smooth`, which
-- overshoots), and the wallpaper visibly swelled ~2.5% off-center, then
-- undershot, before settling: filmed at login with grim at ~30 fps,
-- frames 336-511 ms after start. The wallpaper fades in on its own
-- instead (layer rule in windowrules.lua), so nothing is lost.
hl.animation({ leaf = "monitorAdded", enabled = false })

-- The focus cue. Linear, not `smooth`: `smooth` overshoots (its control
-- points go past 1.0), which on a color fade means the border briefly
-- overshoots its target color instead of settling into it.
hl.animation({ leaf = "border", enabled = true, speed = 1, bezier = "linear" })

-- ============================================================
-- LAYOUT & MISC
-- ============================================================
hl.config({
    dwindle = {
        force_split = 0,

        -- smart_split = false: with it enabled, the split axis AND the side
        -- both came from which of the parent's four diagonal triangles the
        -- cursor sat in -- the tile's aspect ratio was never consulted, so on
        -- a 2560x1440 screen two windows would just as easily end up stacked
        -- (2560x720 each, long and thin) as side by side. Disabled, dwindle
        -- falls back to its default: the axis comes from the aspect ratio
        -- (see split_width_multiplier below) and only the SIDE still follows
        -- the mouse, which is the behaviour we actually want.
        smart_split = false,

        -- Split side by side when width * multiplier > height, top/bottom
        -- otherwise. 1.0 is the neutral threshold and the optimum for keeping
        -- tiles close to square: on 2560x1440 the first split gives two
        -- 1280x1440 columns, each of which then splits into 1280x720 rows.
        -- Raising it (1.4+) biases toward narrow vertical columns.
        split_width_multiplier = 1.0,

        -- Axis frozen at creation time: closing or resizing a neighbour never
        -- silently re-orients an existing container. SUPER+T flips one by hand
        -- (see keybinds.lua) -- that override only holds because this is true.
        preserve_split = true,
        smart_resizing = true,
    },
    -- No "Support Hyprland" dialog after an update: already given to, more
    -- than once.
    ecosystem = {
        no_donation_nag = true,
    },
    misc = {
        -- Hyprland paints its own built-in wallpaper (and a small logo
        -- watermark) on whatever isn't yet covered by a real client --
        -- most visibly for a moment on every `hyprctl reload`/monitor
        -- change, before awww (restore_wallpaper.sh) repaints over it.
        -- Both off, background_color set to solid black, so that gap is
        -- just a flat black frame instead of Hyprland's default art.
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        background_color         = "rgba(000000ff)",

        -- Both default to FALSE, which makes `dpms off` a one-way door:
        -- the panel goes dark and neither moving the mouse nor typing
        -- brings it back. Harmless as long as nothing ever turns the
        -- panel off -- but hypridle now does, at the 5m30 listener, so
        -- these become a safety requirement rather than a convenience.
        -- Set before wiring that listener up, not after.
        mouse_move_enables_dpms  = true,
        key_press_enables_dpms   = true,

        -- Lets a new locker take over a session whose locker died. The
        -- session stays locked either way; without this, a hyprlock crash
        -- strands it on Hyprland's "lockscreen crashed" screen, and even
        -- relaunching hyprlock from a TTY is refused.
        allow_session_lock_restore = true,
    },
})

-- render:cm_auto_hdr = hdredid: fullscreen HDR apps (e.g. Proton games with
-- PROTON_ENABLE_HDR) get the panel's real EDID gamut, not the full BT.2020
-- primaries "hdr" advertises — the latter desaturates everything on
-- displays (all of them) that don't actually cover BT.2020.
--
-- direct_scanout = auto: exclusive-fullscreen surfaces (games) go straight to
-- the DRM plane instead of through the compositor's shader path, replacing
-- what used to be render:cm_fs_passthrough (removed upstream, folded into
-- direct_scanout — see hyprwm/Hyprland PR #13860).
--
-- No more debug:invalidate_fp16 = disable: it worked around the FP16
-- workbuffer invalidation glitch of PR #13860 (dim screen, blur artifacts,
-- oversaturated cursor under HDR), fixed in 0.57 (#15791), where the option
-- stopped doing anything. Should the glitch come back, its successor is
-- debug:invalidate_buffers = 0, which turns off every invalidation.
hl.config({
    render = {
        cm_auto_hdr    = 2, -- hdredid
        direct_scanout = 2, -- auto
    },
})

-- Submodules: monitors/HDR, per-app rules, keyboard shortcuts
require("monitors")
require("windowrules")
require("dialoghold")  -- after windowrules: acts on the "dialog" tag it sets
-- New floating windows in per-context rows instead of stacked dead centre.
require("floatplace")
require("readinghold")
require("keybinds")

-- Machine-local overrides (per-game rules, anything not worth versioning).
-- private.lua is gitignored and absent on a fresh clone. Existence check
-- rather than pcall, which would also swallow errors raised inside it.
-- Unknown window_rule properties are silently ignored, so check names.
if package.searchpath("private", package.path) then require("private") end
