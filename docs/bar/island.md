# Centre island

The middle of the bar: the active window, the workspaces and what's playing.

| Part | Use |
|---|---|
| Active window | The app's name and the window's title |
| Workspaces | A mark for each one. Click a mark to go there. Empty workspaces are hollow |
| Music | The track and its spectrum. Click to play or pause, right-click to open the [player](music.md) |

The island also opens [Veille](veille.md), the [key sheet](key-sheet.md) and [Programme](programme.md)'s reminders.

## Its look

The theme draws the whole bar, shape and colours. Each family has its own:

| Family | Themes | Bar |
|---|---|---|
| Glass | `"style": "default"` in [`shell-theme.json`](../session/theme.md#the-shell-theme) | Floating: a translucent band, the island in the middle, text that follows the wallpaper |
| Ink | `"style": "cartoon"` | Floating: an outlined island in the middle, notches on both sides, nothing under them |
| Tactique | `"style": "cartoon"` with a theme whose corners are cut | Solid: a full band, the centre as a cut tab hanging from it, side sheets attached |

The bar's settings live in `~/.config/hypr/bar.json`. Every key is optional. Saving the file restarts the bar, so the new edge and the new look apply together.

```json
{
  "position": "top",
  "radius": "wide",
  "gap": 7,
  "override": {
    "ink": { "fill": { "opacity": 0.5 } }
  }
}
```

| Key | Values | Default |
|---|---|---|
| `position` | `top` or `bottom` (see [Position](index.md#position)) | `top` |
| `radius` | The windows' corners, which every other corner follows (see below): `none` (square everywhere), `narrow` (16), `medium` (26) or `wide` (36) | `wide` |
| `gap` | `0`–`24`: the space round the windows and the drawers, to the screen's edges and to the bar | `7` |
| `override` | Changes to the theme's bar, key by key. At the top of `override` they apply to every family. Under `glass`, to Glass alone; under `ink`, to Ink and Tactique | None |

### Override keys

There are three levels: the **bar** itself at the top of an override, then the **center** and **sides** zones sitting on it. A zone with no `fill` of its own is transparent and shows the bar beneath it.

```json
{
  "override": {
    "glass": {
      "style": "solid",
      "fill": { "colour": "#000000", "opacity": 1, "blur": false },
      "text": { "mode": "dynamic", "colour": "#FFFFFF" },
      "center": {
        "style": "flush",
        "fill": { "colour": "#000000", "opacity": 1 }
      },
      "sides": {
        "style": "notch",
        "fill": { "colour": "#000000", "opacity": 1 }
      }
    }
  }
}
```

| Bar key | Values |
|---|---|
| `style` | `solid`: one plain bar with concave corners under it and a gap to the windows. `floating`: a band with detached blocks |
| `sheets` | `floating`: the notification centre and Programme sit `gap` from the edges, like windows. `attached`: they carry the bar's side down to the bottom, as wide as that side |
| `fill.colour` | The bar's own colour: `#rrggbb`, `#rrggbbaa` or a role of the theme's palette: `panel`, `card`, `raised`, `accent`, `highlight`, `success`, `info`, `warning`, `danger`, `text` |
| `fill.opacity` | From `0` (none) to `1` (opaque) |
| `fill.blur` | Blur what is behind the bar (Glass only) |
| `text.mode` | `dynamic`: text follows the wallpaper through the bar's fill. `static`: always `text.colour`. Ink is always `static` |
| `text.colour` | The bar's text colour in `static` mode. Ink picks black or white unless one is set |
| `light`, `dark` | `fill` and `text` overrides for one mode |

| Zone key | Values |
|---|---|
| `style` | `center`: `island`, `notch`, `dome`, `pill`, `flush`. `sides`: `none`, `island`, `notch`, `pill` |
| `fill.colour` | The zone's own colour, over the bar, written as the bar's |
| `fill.opacity` | From `0` (none) to `1` (opaque). `1` when a colour is set |
| `fill.blur` | Blur what is behind the centre island (centre only, Glass only) |
| `text.mode` | `dynamic`: the zone's text follows what it really draws, its fill over the wallpaper. `static`: always `text.colour` |
| `text.colour` | The zone's text colour in `static` mode |
| `light`, `dark` | `fill` and `text` overrides for one zone in one mode |

Both zone shapes are honoured in `solid` too: the side shapes are drawn over the bar's surface. `shape` is accepted as an alias of a zone's `style`, and a string shortcut still works (`"center": "notch"`).

A `bar.json` from before `override` still works: everything but `position`, `radius` and `gap` is read as `override.glass`. Installing the bar moves it there and keeps the old file as `bar.json.old`. The older `bar-island.json` and `bar-position.json` are moved the same way and kept as `*.old`.

`radius` and `gap` set every corner of the shell. Nested corners share one centre, so each radius is its neighbour's plus or minus the space between them, and the curves run parallel:

| Corner | Radius | With the defaults |
|---|---|---|
| Windows, drawers | `radius` | 36 |
| Concave corners under the bar, [screen corners](index.md#screen-corners) away from the bar | `radius` + `gap` | 43 |
| Tiles in the drawers | `radius` − 8 | 28 |
| A notch's curves, screen corners on the bar's side | Half the bar's height | 15.5 |
| Everything else: cards, buttons, fields, notifications, the password prompt, [Prisme](../tools/prisme.md), [Screenshot](../tools/screenshot.md), [Roue](../tools/roue.md)'s pastilles (round at `wide`, square at `none`) | Its own, scaled by `radius` / 36 | Its own |

With `none`, every corner in that table is square. Saving `bar.json` applies the window rounding and the gaps in Hyprland at once. Small shapes clamp their radius to half their height.

An Ink theme with `"corners": "cut"` in its [`geometry`](../session/theme.md#theme-files) cuts every corner in that table at 45°, the windows' too. A cut is as deep as the curve it replaces, so it is about 0.6 × the radius long.

An Ink theme draws an ink outline along each shape where it meets the desktop: the concave corners, a notch's curves, the ends of an island or a pill.

## Shapes to try

Change one key, save, and the bar restarts. The centre, in every family:

```json
{ "override": { "center": { "style": "island" } } }
```

```json
{ "override": { "center": { "style": "notch" } } }
```

```json
{ "override": { "center": { "style": "dome" } } }
```

```json
{ "override": { "center": { "style": "pill" } } }
```

```json
{ "override": { "center": { "style": "flush" } } }
```

A full band in Ink, with the centre in the theme's second accent:

```json
{
  "override": {
    "ink": {
      "style": "solid",
      "fill": { "colour": "panel", "opacity": 1 },
      "center": { "fill": { "colour": "highlight" } }
    }
  }
}
```

Different colours in light and dark mode, per zone, in Glass:

```json
{
  "override": {
    "glass": {
      "style": "solid",
      "fill": { "colour": "#000000" },
      "center": {
        "fill": { "colour": "#101010" },
        "light": { "fill": { "colour": "#f5f3ee" }, "text": { "colour": "#1c1c1e" } }
      },
      "sides": {
        "fill": { "colour": "#3a2a5a" },
        "dark": { "text": { "mode": "static", "colour": "#00ffcc" } }
      }
    }
  }
}
```
