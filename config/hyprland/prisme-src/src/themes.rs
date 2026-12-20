//! The shell's themes, read from ~/.config/hypr/themes/*.json (the same
//! files Quickshell and shell-theme.py read), and the selection in
//! ~/.config/hypr/shell-theme.json: the look ("cartoon" is Ink, anything
//! else Glass) and the theme. Prisme writes both back on Enter;
//! Quickshell watches the file and recolours the shell.

use serde_json::Value;
use std::path::PathBuf;
use std::sync::OnceLock;

/// One mode's colours, as #rrggbb.
#[derive(Clone, Debug, Default)]
pub struct Colors {
    pub panel: String,
    pub card: String,
    pub primary: String,
    pub on_accent: String,
    pub accent: String,
    pub highlight: String,
    pub success: String,
    pub info: String,
    pub danger: String,
}

#[derive(Clone, Debug)]
pub struct Theme {
    pub id: String,
    pub name: String,
    /// `geometry.corners` is "cut": corners cut at 45°, in Ink.
    pub cut: bool,
    pub dark: Colors,
    pub light: Colors,
}

impl Theme {
    pub fn colors(&self, dark: bool) -> &Colors {
        if dark { &self.dark } else { &self.light }
    }
}

fn hypr_dir() -> Option<PathBuf> {
    Some(PathBuf::from(std::env::var("HOME").ok()?).join(".config/hypr"))
}

/// bar.json's `radius`, 0 (none) to 36 (wide), as Hyprland reads it:
/// restart-quickshell-bar.sh copies it to ~/.config/hypr/bar-radius. Wide
/// without the file.
fn bar_radius() -> f64 {
    static RADIUS: OnceLock<f64> = OnceLock::new();
    *RADIUS.get_or_init(|| {
        hypr_dir()
            .and_then(|d| std::fs::read_to_string(d.join("bar-radius")).ok())
            .and_then(|t| t.trim().parse::<f64>().ok())
            .filter(|r| (0.0..=64.0).contains(r))
            .unwrap_or(36.0)
    })
}

/// A corner designed at `wide`, scaled to the radius chosen: square with
/// `none`, as the shell's IslandStyle.round().
pub fn round(r: f64) -> f64 {
    r * bar_radius() / 36.0
}

fn is_hex(v: &str) -> bool {
    v.len() == 7 && v.starts_with('#') && v[1..].chars().all(|c| c.is_ascii_hexdigit())
}

fn colors(mode: &Value) -> Option<Colors> {
    let get = |group: &str, key: &str| -> Option<String> {
        let v = mode.get(group)?.get(key)?.as_str()?;
        is_hex(v).then(|| v.to_lowercase())
    };
    // Required of a theme, though nothing here draws with it.
    get("accents", "warning")?;
    Some(Colors {
        panel: get("surfaces", "panel")?,
        card: get("surfaces", "card")?,
        primary: get("text", "primary")?,
        on_accent: get("text", "on-accent")?,
        accent: get("accents", "active")?,
        highlight: get("accents", "highlight")?,
        success: get("accents", "success")?,
        info: get("accents", "info")?,
        danger: get("accents", "danger")?,
    })
}

fn parse(id: &str, text: &str) -> Option<Theme> {
    let v: Value = serde_json::from_str(text).ok()?;
    if v.get("schema")?.as_str()? != "coucou-theme/1" {
        return None;
    }
    let modes = v.get("modes")?;
    Some(Theme {
        id: id.to_string(),
        name: v.get("name").and_then(Value::as_str).unwrap_or(id).to_string(),
        cut: v.pointer("/geometry/corners").and_then(Value::as_str) == Some("cut"),
        dark: colors(modes.get("dark")?)?,
        light: colors(modes.get("light")?)?,
    })
}

/// Every valid theme, by name.
pub fn load_all() -> Vec<Theme> {
    let Some(dir) = hypr_dir().map(|d| d.join("themes")) else {
        return Vec::new();
    };
    let mut out: Vec<Theme> = std::fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| {
            let path = e.path();
            if path.extension()? != "json" {
                return None;
            }
            let id = path.file_stem()?.to_string_lossy().into_owned();
            parse(&id, &std::fs::read_to_string(&path).ok()?)
        })
        .collect();
    out.sort_by_key(|t| t.name.to_lowercase());
    out
}

fn selection_path() -> Option<PathBuf> {
    Some(hypr_dir()?.join("shell-theme.json"))
}

/// The look (true: Ink) and the theme id in use.
pub fn selection() -> (bool, Option<String>) {
    let v: Value = selection_path()
        .and_then(|p| std::fs::read_to_string(p).ok())
        .and_then(|t| serde_json::from_str(&t).ok())
        .unwrap_or(Value::Null);
    let ink = v.get("style").and_then(Value::as_str) == Some("cartoon");
    (ink, v.get("theme").and_then(Value::as_str).map(str::to_string))
}

/// Writes the band chosen on Enter: an Ink theme (`Some(id)`, the
/// "cartoon" style with that theme), or Glass (`None`: the "default" style,
/// keeping the theme it had, as the shell's theme picker does, so going
/// back to Ink finds it again). Anything else in the file stays; written in
/// one step, so Quickshell's watcher never reads half of it.
pub fn select(theme: Option<&str>) {
    let Some(path) = selection_path() else {
        return;
    };
    let mut v: Value = std::fs::read_to_string(&path)
        .ok()
        .and_then(|t| serde_json::from_str(&t).ok())
        .filter(Value::is_object)
        .unwrap_or_else(|| serde_json::json!({ "style": "default" }));
    let style = if theme.is_some() { "cartoon" } else { "default" };
    let same_theme = theme.is_none_or(|id| v.get("theme").and_then(Value::as_str) == Some(id));
    if v.get("style").and_then(Value::as_str) == Some(style) && same_theme {
        return;
    }
    v["style"] = Value::String(style.to_string());
    if let Some(id) = theme {
        v["theme"] = Value::String(id.to_string());
    }
    let tmp = path.with_extension("json.prisme");
    let text = serde_json::to_string_pretty(&v).unwrap_or_default() + "\n";
    if std::fs::write(&tmp, text).is_ok() {
        let _ = std::fs::rename(&tmp, &path);
    }
}

/// #rrggbb as (r, g, b) in 0..1.
pub fn rgb(hex: &str) -> (f64, f64, f64) {
    let c = |i: usize| u8::from_str_radix(hex.get(i..i + 2).unwrap_or("00"), 16).unwrap_or(0) as f64 / 255.0;
    (c(1), c(3), c(5))
}

/// `a` taken `t` of the way toward `b`, as #rrggbb.
pub fn mix(a: &str, b: &str, t: f64) -> String {
    let (x, y) = (rgb(a), rgb(b));
    let m = |p: f64, q: f64| ((p + (q - p) * t) * 255.0).round().clamp(0.0, 255.0) as u8;
    format!("#{:02x}{:02x}{:02x}", m(x.0, y.0), m(x.1, y.1), m(x.2, y.2))
}

/// Where a wallpaper goes, read from the end of its name:
/// `<name>-<palette>-<look>-<light|dark>.<ext>`, e.g.
/// `collines-everforest-ink-dark.jxl`. The palette is a theme id, the
/// longest one winning (a `catppuccin-latte` is not taken for `latte`);
/// the look, `ink` or `glass`, and the mode can be left out. Returns
/// whether Glass has it, and the Ink theme it is filed under:
/// `-nord-ink` is Ink · Nord's alone, `-nord` goes with both looks, and
/// `-nord-glass` or no palette is Glass's alone.
pub fn filing(name: &str, themes: &[Theme]) -> (bool, Option<usize>) {
    let stem = name.rsplit_once('.').map_or(name, |(s, _)| s);
    let stem = stem.strip_suffix("-light").or_else(|| stem.strip_suffix("-dark")).unwrap_or(stem);
    let (stem, look) = match stem.rsplit_once('-') {
        Some((rest, l)) if l.eq_ignore_ascii_case("ink") || l.eq_ignore_ascii_case("glass") => {
            (rest, Some(l.to_ascii_lowercase()))
        }
        _ => (stem, None),
    };
    let palette = themes
        .iter()
        .enumerate()
        .filter(|(_, t)| stem.strip_suffix(t.id.as_str()).is_some_and(|r| r.len() > 1 && r.ends_with('-')))
        .max_by_key(|(_, t)| t.id.len())
        .map(|(i, _)| i);
    match (palette, look.as_deref()) {
        (Some(p), Some("ink")) => (false, Some(p)),
        (Some(p), None) => (true, Some(p)),
        _ => (true, None),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_a_theme() {
        let t = parse("x", r##"{"schema":"coucou-theme/1","name":"X","modes":{
            "dark":{"surfaces":{"panel":"#111111","card":"#222222","card-hover":"#333333"},
                    "text":{"primary":"#ffffff","secondary":"#cccccc","muted":"#999999","on-accent":"#000000"},
                    "accents":{"active":"#ff0000","highlight":"#00ff00","success":"#0000ff","info":"#00ffff","warning":"#ffff00","danger":"#ff00ff","magenta":"#aa00aa"}},
            "light":{"surfaces":{"panel":"#eeeeee","card":"#dddddd","card-hover":"#cccccc"},
                    "text":{"primary":"#000000","secondary":"#333333","muted":"#666666","on-accent":"#ffffff"},
                    "accents":{"active":"#ff0000","highlight":"#00ff00","success":"#0000ff","info":"#00ffff","warning":"#ffff00","danger":"#ff00ff"}}}}"##).unwrap();
        assert_eq!(t.name, "X");
        assert_eq!(t.dark.accent, "#ff0000");
        assert!(parse("x", r#"{"schema":"other"}"#).is_none());
    }

    #[test]
    fn mixes() {
        assert_eq!(mix("#000000", "#ffffff", 0.5), "#808080");
    }

    fn theme(id: &str) -> Theme {
        let c = Colors::default();
        Theme { id: id.into(), name: id.into(), cut: false, dark: c.clone(), light: c }
    }

    #[test]
    fn a_wallpaper_is_filed_by_the_end_of_its_name() {
        let ts = [theme("latte"), theme("catppuccin-latte"), theme("nord")];
        let f = |n: &str| filing(n, &ts);
        assert_eq!(f("soleil-catppuccin-latte-ink-light.jxl"), (false, Some(1)));
        assert_eq!(f("soleil-catppuccin-latte-ink-dark.jxl"), (false, Some(1)));
        assert_eq!(f("cafe-au-lait-latte-Ink.png"), (false, Some(0)));
        // No look: both.
        assert_eq!(f("fjord-nord-dark.jpg"), (true, Some(2)));
        assert_eq!(f("fjord-nord.jpg"), (true, Some(2)));
        // Glass, no name, or no known palette: Glass alone.
        assert_eq!(f("fjord-nord-glass-light.jxl"), (true, None));
        assert_eq!(f("nord-ink-light.jxl"), (true, None));
        assert_eq!(f("fjord-nordic-ink-light.jxl"), (true, None));
        assert_eq!(f("coucou-aube-plis-dark.jxl"), (true, None));
    }
}
