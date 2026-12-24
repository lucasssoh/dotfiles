pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The bar's look, from ~/.config/hypr/bar.json (bar-island.json before it,
// still read when bar.json is missing). Every key is optional.
//
// The family (Glass, Ink or Tactique, see `families`) gives the whole bar,
// shape and paint. bar.json keeps three keys of its own and overrides the
// rest:
//
//   {
//     "position": "top",          top or bottom (read by BarPosition)
//     "radius": "wide",           one curve for windows, bar and screen
//     "gap": 7,                   the windows' distance to the edges
//     "override": {               over every family...
//       "glass": {...},           ...then over Glass alone
//       "ink": {...}              ...or over Ink and Tactique
//     }
//   }
//
// An override, at any of its three places, takes these keys:
//
//     "style": "solid",           solid: one bar. floating: band + blocks
//     "sheets": "attached",       floating or attached side sheets
//     "fill": {...},              the BAR's own surface
//     "text": {...},              the BAR's own text defaults
//     "light": {...}, "dark": {...},
//     "center": {                 the centre zone, on top of the bar
//       "style": "flush",         flush, island, notch, dome or pill
//       "fill": {...}, "text": {...},
//       "light": {...}, "dark": {...}
//     },
//     "sides": {                  the left/right zone, on top of the bar
//       "style": "notch",         none, island, notch or pill
//       "fill": {...}, "text": {...},
//       "light": {...}, "dark": {...}
//     }
//
// A colour is #rrggbb, #aarrggbb or a role of the theme's palette (see
// paint). A zone with no `fill` is transparent and shows the bar beneath
// it. Old flat configs, with no zone object, still get their fill on both
// zones as before.
//
// Read live by IslandStyle: the look needs no restart, though BarPosition
// restarts the bar on every save so the edge is re-read too.
Singleton {
    id: root

    readonly property string configPath: Quickshell.env("HOME") + "/.config/hypr/bar.json"
    readonly property string legacyPath: Quickshell.env("HOME") + "/.config/hypr/bar-island.json"

    // The raw file, kept so a light/dark switch re-resolves without a read.
    property var config: ({})
    property bool legacy: false
    readonly property bool darkMode: !AppearanceState.ready || AppearanceState.dark

    property bool solid: false
    // The two zones' own styles. Both are honoured in solid too: the side
    // shapes are drawn over the bar's surface.
    property string style: "island"         // the centre's shape
    property string sides: "none"           // the side blocks' shape

    // Level 1: the bar itself. `barFill` is also the band's material in
    // floating style (BandTint reads it), so the contrast maths follows
    // what is actually drawn.
    property color barBackground: "#000000"
    property real barAlpha: 1
    property bool barBlur: false
    property bool barDynamic: true
    property color barTextColour: "#f2f2f7"
    property color barFill: "#000000"

    // Level 2: the centre. The old names stay the centre's so existing
    // consumers (IslandGlass, the notch strip) keep the right surface.
    property bool dynamic: true
    property color background: "#2c2c2e"
    property real alpha: 0.20
    property bool blur: false
    property color textColour: "#f2f2f7"
    property color fill: "transparent"

    // Level 3: the side blocks. `sideFill` is what they really sit on:
    // their own shape when drawn, otherwise the bar's surface.
    property color sideBackground: "#000000"
    property real sideAlpha: 0
    property bool sideBlur: false
    property bool sideDynamic: true
    property color sideTextColour: "#f2f2f7"
    // Cartoon: black or white on the theme's accent, for what sits on it
    // outside the zones (Programme's pill).
    property color accentInk: "#000000"

    // Black or white, whichever stands out more on `bg` (WCAG contrast).
    function strongInk(bg) {
        const q = Qt.color(bg);
        const lin = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        const l = 0.2126 * lin(q.r) + 0.7152 * lin(q.g) + 0.0722 * lin(q.b);
        return 1.05 / (l + 0.05) >= (l + 0.05) / 0.05 ? "#ffffff" : "#000000";
    }
    property color sideFill: "transparent"
    property color backdropFill: "transparent"
    property color cornerFill: "transparent"
    readonly property bool sideVeil: !root.solid
    property real sideFillet: 18
    property bool _fillLightText: true

    // Two settings from bar.json, `radius` (the windows' corners, none,
    // narrow, medium or wide) and `gap`
    // (their distance to the screen's edge and to the bar, on every side).
    // Every other corner is concentric with its neighbour: its radius is
    // that one's plus or minus the distance between them, so the curves
    // run parallel.
    //   outerRadius   radius + gap: the concave corners under the bar and
    //                 the screen corners away from it
    //   drawerRadius  outerRadius - gap: a drawer hangs `gap` from the bar
    //                 and the edge, like a window
    //   tileRadius    radius - 8: the tiles, rows and cards in a drawer.
    //                 Not the strict concentric value (the drawer's minus
    //                 its 16 px inset), which made them near square: they
    //                 keep the rounder shape they had, 28 by default.
    //   barCurve      half the bar's height: what belongs to the bar (a
    //                 notch's S, the screen corners it fills), whatever
    //                 the radius
    // Small shapes still clamp to half their height.
    property real radius: 36
    // bar.json's `radius`, from none (square everywhere) to wide.
    readonly property var radii: ({ none: 0, narrow: 16, medium: 26, wide: 36 })
    // `none`: every corner square, the derived ones too.
    readonly property bool square: root.radius === 0
    // A component's own corner, designed at `wide`, scaled to the radius
    // chosen and squared by `none`: what every fixed radius goes through.
    function round(r: real): real { return root.square ? 0 : r * root.radius / root.radii.wide; }
    // The theme's `geometry.corners: "cut"` (ShellTheme.cut): every corner
    // cut at 45° instead of rounded, drawn by CutPane. A cut keeps the
    // corner's depth, like Hyprland's rounding_power 1: its leg is
    // r * (2 - sqrt 2), about 0.59 r, so the shell's cuts match the
    // windows'.
    readonly property bool cut: ShellTheme.cut
    function cutSize(r: real): real { return r * (2 - Math.SQRT2); }
    property int edgeGap: 7
    // bar.json's `sheets`: "floating" (default), the side sheets set apart
    // like windows, or "attached", carrying the bar's side down the edge
    // (modules/SideSheet.qml).
    property bool sheetsAttached: false
    readonly property int band: 31                // shell.qml's bandHeight
    readonly property real outerRadius: root.square ? 0 : root.radius + root.edgeGap
    readonly property real drawerRadius: root.square ? 0 : Math.max(6, root.outerRadius - root.edgeGap)
    readonly property real tileRadius: root.square ? 0 : Math.max(6, root.radius - 8)
    readonly property real barCurve: root.square ? 0 : root.band / 2

    property real inset: 2
    property real innerInset: 2
    property real edgeRadius: 18
    property real innerRadius: 18
    property real fillet: 18
    // A solid bar, or side notches (which reach the band's bottom): the
    // gap between the bar and the windows (the same as on every other
    // side), and the concave corners under it, concentric with the
    // windows' own.
    readonly property int gap: root.solid || root.sides === "notch" ? root.edgeGap : 0
    readonly property real cornerRadius: root.outerRadius

    onDarkModeChanged: root.resolve()
    Connections {
        target: ShellTheme
        function onCartoonChanged() { Qt.callLater(root.resolve) }
        function onCutChanged() { Qt.callLater(root.resolve) }
        function onColoursChanged() { Qt.callLater(root.resolve) }
    }

    FileView {
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.legacy = false; root.adopt(text()); }
        onLoadFailed: { root.legacy = true; legacyFile.reload(); }
    }
    FileView {
        id: legacyFile
        path: root.legacyPath
        watchChanges: true
        printErrors: false
        onFileChanged: if (root.legacy) reload()
        onLoaded: if (root.legacy) root.adopt(text())
        onLoadFailed: if (root.legacy) root.adopt("{}")
    }

    function adopt(raw) {
        try {
            root.config = JSON.parse(raw) || {};
        } catch (e) {
            // Mid-save or a typo: keep what is on screen until it parses.
            console.warn("[bar] " + (root.legacy ? root.legacyPath : root.configPath) + ": " + e);
            return;
        }
        root.resolve();
    }

    // Each family's own bar, written as bar.json would be. A theme with
    // cut corners is Tactique, any other Ink theme is standard. A colour
    // may be a role of the theme's palette (roles below).
    readonly property var families: ({
        glass: {
            style: "floating", center: "island", sides: "none",
            fill: { colour: "#2c2c2e", opacity: 0.2, blur: false },
            text: { mode: "dynamic", colour: "#f2f2f7" }
        },
        ink: {
            style: "floating", sheets: "floating",
            fill: { colour: "panel", opacity: 0 },
            center: { style: "island", fill: { colour: "accent", opacity: 1 } },
            sides: { style: "notch", fill: { colour: "panel", opacity: 1 } }
        },
        tactique: {
            style: "solid", sheets: "attached",
            fill: { colour: "panel", opacity: 1 },
            center: { style: "notch", fill: { colour: "accent", opacity: 1 } },
            sides: { style: "none" }
        }
    })
    readonly property string family: !ShellTheme.cartoon ? "glass" : ShellTheme.cut ? "tactique" : "ink"
    // What bar.json keeps for itself, whatever the family.
    readonly property var personal: ["position", "gap", "radius"]

    // The family's bar, then bar.json's own keys, then `override` (its
    // glass or ink part last). A file from before `override` is read as
    // if all but its personal keys sat in override.glass, which is what
    // the bar-config hook turns it into.
    function effective(raw) {
        const obj = v => v && typeof v === "object" && !Array.isArray(v) ? v : {};
        function merge(base, top) {
            const out = Object.assign({}, base);
            for (const k in top) {
                const b = out[k], t = top[k];
                out[k] = obj(b) === b && obj(t) === t ? merge(b, t) : t;
            }
            return out;
        }
        const look = ShellTheme.cartoon ? "ink" : "glass";
        const own = {};
        for (const k of root.personal)
            if (raw[k] !== undefined) own[k] = raw[k];
        let override = obj(raw.override);
        if (raw.override === undefined) {
            const old = {};
            for (const k in raw)
                if (root.personal.indexOf(k) < 0) old[k] = raw[k];
            override = { glass: old };
        }
        const common = {};
        for (const k in override)
            if (k !== "glass" && k !== "ink") common[k] = override[k];
        return [own, common, obj(override[look])].reduce(merge, root.families[root.family]);
    }

    // A palette role, or #rrggbb / #aarrggbb as written.
    function paint(v) {
        const roles = {
            panel: ShellTheme.surfacePanel, card: ShellTheme.surfaceCard,
            raised: ShellTheme.surfaceCardRaised, accent: ShellTheme.accent,
            highlight: ShellTheme.highlight, success: ShellTheme.success,
            info: ShellTheme.info, warning: ShellTheme.warning, danger: ShellTheme.danger,
            text: ShellTheme.textPrimary
        };
        return typeof v === "string" && roles[v] !== undefined ? String(roles[v]) : v;
    }

    function resolve() {
        const c = root.effective(root.config || {});
        const obj = v => v && typeof v === "object" && !Array.isArray(v) ? v : {};
        const isColour = v => typeof v === "string" && /^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(root.paint(v));
        const isNumber = v => typeof v === "number" && isFinite(v);
        const between = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
        const first = (...vs) => vs.find(v => v !== undefined);
        const modeKey = root.darkMode ? "dark" : "light";
        const topMode = obj(c[modeKey]);
        // Cartoon paints what `c` asks for, a palette role or a colour,
        // opaque by default, with no blur and a fixed black or white ink:
        // it has to read at a glance.
        const cartoon = ShellTheme.cartoon;
        const paper = ShellTheme.surfacePanel;
        root.accentInk = root.strongInk(ShellTheme.accent);
        const zonePaper = ShellTheme.surfaceCard;

        root.solid = c.style === "solid";

        // One of a fixed list, so what has to clear the corners (Firefox's
        // tab strip) can plan for the widest. An older number snaps to the
        // nearest.
        const requestedRadius = first(c.radius, obj(c.shape).radius);
        if (typeof requestedRadius === "string" && root.radii[requestedRadius] !== undefined) {
            root.radius = root.radii[requestedRadius];
        } else {
            if (requestedRadius !== undefined)
                console.warn("[bar] radius is none, narrow, medium or wide");
            root.radius = isNumber(requestedRadius)
                ? Object.values(root.radii).reduce((a, b) =>
                    Math.abs(b - requestedRadius) < Math.abs(a - requestedRadius) ? b : a)
                : root.radii.wide;
        }
        if (c.gap !== undefined && !isNumber(c.gap))
            console.warn("[bar] gap must be a number");
        root.edgeGap = isNumber(c.gap) ? Math.round(between(c.gap, 0, 24)) : 7;
        if (c.sheets !== undefined && c.sheets !== "floating" && c.sheets !== "attached")
            console.warn("[bar] sheets must be floating or attached");
        root.sheetsAttached = c.sheets === "attached";

        // A string is the old flat shape key; an object is a zone with its
        // own fill and text. `shape` and `style` are aliases inside a zone.
        const centerCfg = obj(c.center);
        const sidesCfg = obj(c.sides);
        const shape = obj(c.shape);
        const legacyCentre = first(
            typeof c.center === "string" ? c.center : undefined,
            typeof c.centre === "string" ? c.centre : undefined,
            typeof shape.style === "string" ? shape.style : undefined,
            typeof c.style === "string" && c.style !== "solid" && c.style !== "floating"
                ? c.style : undefined);

        const shapes = {
            island: { inset: 2, innerInset: 2, edge: root.radius, inner: root.radius, fillet: 0 },
            notch: { inset: 0, innerInset: 0, edge: 0, inner: root.radius, fillet: root.barCurve },
            dome: { inset: 0, innerInset: 0, edge: 0, inner: Math.max(18, root.radius), fillet: 0 },
            pill: { inset: 2, innerInset: 2, edge: 999, inner: 999, fillet: 0 },
            flush: { inset: 0, innerInset: 0, edge: 0, inner: 0, fillet: 0 }
        };
        const known = s => Object.prototype.hasOwnProperty.call(shapes, s);
        const centreShape = first(centerCfg.shape, centerCfg.style, legacyCentre);
        if (centreShape !== undefined && !known(centreShape))
            console.warn("[bar] unknown centre style " + centreShape);
        root.style = known(centreShape) ? centreShape : "island";
        const s = shapes[root.style];
        root.inset = s.inset;
        root.innerInset = s.innerInset;
        root.edgeRadius = s.edge;
        root.innerRadius = s.inner;
        root.fillet = s.fillet;

        const sideShapes = ["none", "island", "notch", "pill"];
        const sideShape = first(sidesCfg.shape, sidesCfg.style,
                                typeof c.sides === "string" ? c.sides : undefined);
        root.sides = sideShapes.indexOf(sideShape) >= 0 ? sideShape : "none";

        // ---- level 1: the bar ------------------------------------------
        const bf = Object.assign({}, obj(c.fill), obj(topMode.fill));
        const barColour = first(bf.colour, c.background);
        const barOpacity = first(bf.opacity, c.opacity);
        const barBg = isColour(barColour) ? root.paint(barColour)
            : cartoon ? paper
            : root.solid ? (root.darkMode ? "#000000" : "#f5f3ee") : "#0c0c0e";
        const barA = isNumber(barOpacity) ? between(barOpacity, 0, 1)
            : root.solid ? 1 : 0.45;
        const br = Qt.color(barBg);
        root.barBackground = barBg;
        root.barAlpha = barA;
        root.barFill = Qt.rgba(br.r, br.g, br.b, barA);
        const bBlur = first(bf.blur, c.blur);
        root.barBlur = typeof bBlur === "boolean" ? bBlur : false;
        const bt = Object.assign({}, obj(c.text), obj(topMode.text));
        root.barDynamic = !cartoon && first(bt.mode, c.mode, root.solid ? "static" : "dynamic") !== "static";
        root.barTextColour = isColour(bt.colour) ? root.paint(bt.colour)
            : cartoon ? root.strongInk(barBg)
            : typeof c.text === "string" ? c.text
            : root.solid ? (root.darkMode ? "#f2f2f7" : "#1c1c1e") : "#f2f2f7";

        // ---- levels 2 and 3: the zones ---------------------------------
        // A zone with no object is the legacy zone: it still inherits the
        // flat fill. A real zone is transparent until it asks for a fill.
        function zone(cfg, defaultMode) {
            const legacyZone = Object.keys(cfg).length === 0;
            const zm = obj(cfg[modeKey]);
            const f = Object.assign({}, legacyZone ? obj(c.fill) : {},
                                    obj(cfg.fill),
                                    legacyZone ? obj(topMode.fill) : {},
                                    obj(zm.fill));
            const t = Object.assign({}, obj(c.text), obj(cfg.text),
                                    obj(topMode.text), obj(zm.text));
            const colour = first(f.colour, legacyZone ? c.background : undefined);
            const opacity = first(f.opacity, legacyZone ? c.opacity : undefined);
            const hasFill = isColour(colour);
            const useCartoon = cartoon;
            const bg = hasFill ? root.paint(colour)
                : useCartoon ? (legacyZone ? (root.solid ? zonePaper : paper) : "transparent")
                : legacyZone ? (root.solid ? (root.darkMode ? "#000000" : "#f5f3ee") : "#2c2c2e")
                             : "#000000";
            const a = isNumber(opacity) ? between(opacity, 0, 1)
                : useCartoon ? (legacyZone || hasFill ? 1 : 0)
                : !legacyZone ? (hasFill ? 1 : 0)
                : root.solid ? 1 : 0.20;
            const rgb = Qt.color(bg);
            const lum = 0.2126 * rgb.r + 0.7152 * rgb.g + 0.0722 * rgb.b;
            // A translucent fill is mostly what is BEHIND it. Blend towards
            // mid-grey for the static fallback: black at 0 % must not ask
            // for white text on a white wallpaper.
            const chosen = first(t.colour, typeof c.text === "string" ? c.text : undefined);
            // Cartoon: black or white for the fill under the text, the
            // zone's own or else the bar's (a solid bar's band, the
            // wallpaper's paper otherwise).
            const under = a >= 0.05 ? bg : root.solid ? barBg : paper;
            const ink = isColour(chosen) ? root.paint(chosen)
                : useCartoon ? root.strongInk(under)
                : root.solid ? ((lum * a + 0.5 * (1 - a)) < 0.5 ? "#f2f2f7" : "#1c1c1e")
                             : "#f2f2f7";
            const b = first(f.blur, legacyZone ? c.blur : undefined);
            return {
                background: bg, alpha: a,
                blur: useCartoon ? false : typeof b === "boolean" ? b : false,
                // An opaque cartoon fill hides the wallpaper: its ink is fixed.
                dynamic: !useCartoon && first(t.mode, c.mode, defaultMode) !== "static",
                textColour: ink,
                fill: Qt.rgba(rgb.r, rgb.g, rgb.b, a)
            };
        }

        // The sides have always been contrast-driven; only the centre of a
        // solid bar defaults to static text.
        const centre = zone(centerCfg, root.solid ? "static" : "dynamic");
        const side = zone(sidesCfg, "dynamic");

        // Source-over of a zone's fill on the bar beneath it. In solid
        // style the bar is opaque, so a transparent zone still has a real
        // surface under its text; the ink must judge that, not the wallpaper.
        function over(top, base) {
            const a = top.a;
            return Qt.rgba(a * top.r + (1 - a) * base.r,
                           a * top.g + (1 - a) * base.g,
                           a * top.b + (1 - a) * base.b, 1);
        }

        root.background = centre.background;
        root.alpha = centre.alpha;
        root.blur = centre.blur;
        root.dynamic = centre.dynamic;
        root.textColour = centre.textColour;
        root.fill = root.solid ? over(centre.fill, root.barFill) : centre.fill;
        const cr = Qt.color(centre.background);
        root._fillLightText = (0.2126 * cr.r + 0.7152 * cr.g + 0.0722 * cr.b) * centre.alpha
                              + 0.5 * (1 - centre.alpha) < 0.5;

        root.sideBackground = side.background;
        root.sideAlpha = side.alpha;
        root.sideBlur = side.blur;
        root.sideDynamic = side.dynamic;
        root.sideTextColour = side.textColour;
        // Side blocks sit on their own shape when one is drawn, otherwise
        // on the bar's surface (or just the band in a floating bar).
        root.sideFill = root.sides !== "none" ? side.fill
            : root.solid ? root.barFill : "transparent";
        root.backdropFill = root.solid ? root.barFill : root.sideFill;
        // The concave corners under a solid bar, at the screen's edges: in
        // the sides' colour when notch sides reach those edges.
        root.cornerFill = !root.solid ? "transparent"
            : root.sides === "notch" ? root.sideFill : root.barFill;
        root.sideFillet = isNumber(sidesCfg.fillet) ? between(sidesCfg.fillet, 0, 32) : root.barCurve;
    }
}
