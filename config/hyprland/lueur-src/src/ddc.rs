//! The DDC/CI side: one thread, the only one that calls libddcutil.
//!
//! The main thread hands it jobs through `Queue`, which keeps at most one
//! pending write per screen and setting: a slider dragged across the bar
//! sends dozens of values, and only the last one still waiting is written.
//! Answers go back through `Replies`, and a byte on a pipe wakes poll(2).

use std::collections::HashMap;
use std::fs::File;
use std::io::Write;
use std::path::PathBuf;
use std::sync::{Arc, Condvar, Mutex};
use std::time::{Duration, Instant};

use serde_json::{json, Value};

use crate::ffi::{self, DisplayHandle, NonTableValue};

pub const BRIGHTNESS: u8 = 0x10;
pub const CONTRAST: u8 = 0x12;
pub const PRESET: u8 = 0x14;
pub const GAIN_R: u8 = 0x16;
pub const GAIN_G: u8 = 0x18;
pub const GAIN_B: u8 = 0x1A;
/// Some screens (the Mi Monitor) store a level at once but sometimes show
/// it only after a second write, and say the new value either way. So each
/// level is written again once the values stop coming.
const LEVELS: [u8; 5] = [BRIGHTNESS, CONTRAST, GAIN_R, GAIN_G, GAIN_B];
const ECHO_AFTER: Duration = Duration::from_millis(300);
pub const INPUT: u8 = 0x60;
pub const POWER: u8 = 0xD6;

/// Warmth lowers the blue gain by up to this share, and green by a quarter
/// of it, from the gains the screen had when warmth was first used.
const WARM_BLUE: f64 = 0.55;
const WARM_GREEN: f64 = 0.14;

#[derive(Clone, Debug, PartialEq)]
pub enum Setting {
    Brightness(u8),
    Contrast(u8),
    Preset(String),
    Input(String),
    Warmth(u8),
    PowerOff,
}

impl Setting {
    pub fn key(&self) -> &'static str {
        match self {
            Setting::Brightness(_) => "brightness",
            Setting::Contrast(_) => "contrast",
            Setting::Preset(_) => "preset",
            Setting::Input(_) => "input",
            Setting::Warmth(_) => "warmth",
            Setting::PowerOff => "power",
        }
    }

    pub fn value(&self) -> Value {
        match self {
            Setting::Brightness(v) | Setting::Contrast(v) | Setting::Warmth(v) => json!(v),
            Setting::Preset(s) | Setting::Input(s) => json!(s),
            Setting::PowerOff => json!("off"),
        }
    }

    pub fn parse(feature: &str, value: &Value) -> Option<Setting> {
        let pct = || value.as_u64().filter(|v| *v <= 100).map(|v| v as u8);
        let name = || value.as_str().map(str::to_string);
        Some(match feature {
            "brightness" => Setting::Brightness(pct()?),
            "contrast" => Setting::Contrast(pct()?),
            "warmth" => Setting::Warmth(pct()?),
            "preset" => Setting::Preset(name()?),
            "input" => Setting::Input(name()?),
            "power" if value.as_str() == Some("off") => Setting::PowerOff,
            _ => return None,
        })
    }
}

#[derive(Debug)]
pub enum Job {
    /// Look for screens again (start-up, a screen plugged or unplugged).
    Scan,
    /// Read the settings of every screen again (the drawer opened).
    Refresh,
    Set { id: String, setting: Setting },
}

pub enum Reply {
    Displays(Vec<Value>),
    Done { id: String, setting: Setting },
    Failed { id: String, feature: &'static str, error: String },
}

#[derive(Default)]
pub struct Queue {
    jobs: Mutex<Vec<Job>>,
    wake: Condvar,
}

impl Queue {
    pub fn push(&self, job: Job) {
        let mut jobs = self.jobs.lock().unwrap();
        let same = jobs.iter().position(|j| match (j, &job) {
            (Job::Scan, Job::Scan) | (Job::Refresh, Job::Refresh) => true,
            (Job::Set { id: a, setting: sa }, Job::Set { id: b, setting: sb }) => a == b && sa.key() == sb.key(),
            _ => false,
        });
        match same {
            // Still waiting: the newer value takes its place in line.
            Some(i) => jobs[i] = job,
            None => jobs.push(job),
        }
        self.wake.notify_one();
    }

    /// The next job, or None once `until` passes with none.
    fn pop(&self, until: Option<Instant>) -> Option<Job> {
        let mut jobs = self.jobs.lock().unwrap();
        loop {
            if !jobs.is_empty() {
                return Some(jobs.remove(0));
            }
            match until {
                None => jobs = self.wake.wait(jobs).unwrap(),
                Some(t) => {
                    let left = t.saturating_duration_since(Instant::now());
                    if left.is_zero() {
                        return None;
                    }
                    jobs = self.wake.wait_timeout(jobs, left).unwrap().0;
                }
            }
        }
    }
}

pub struct Replies {
    pub list: Mutex<Vec<Reply>>,
    pub pipe: File,
}

impl Replies {
    fn send(&self, r: Reply) {
        self.list.lock().unwrap().push(r);
        let _ = (&self.pipe).write_all(&[1]);
    }
}

struct Feature {
    max: u16,
    value: u16,
}

struct Screen {
    id: String,
    name: String,
    connector: String,
    dh: DisplayHandle,
    /// Settings the screen announces, with the values it lists for NC ones.
    caps: HashMap<u8, Vec<u8>>,
    current: HashMap<u8, Feature>,
    /// Gains (r, g, b) warmth is measured from.
    neutral: Option<(u16, u16, u16)>,
    warmth: u8,
    /// Levels written since the last echo, to write once more.
    echo: Vec<(u8, u16)>,
}

pub fn spawn(queue: Arc<Queue>, replies: Arc<Replies>) {
    std::thread::Builder::new()
        .name("ddc".into())
        .spawn(move || Worker { screens: Vec::new(), replies, detected: false, echo_at: None }.run(queue))
        .expect("spawn the DDC thread");
}

struct Worker {
    screens: Vec<Screen>,
    replies: Arc<Replies>,
    /// The library detects the screens as it starts: only later scans
    /// (a screen plugged or unplugged) ask it to look again.
    detected: bool,
    echo_at: Option<Instant>,
}

impl Worker {
    fn run(mut self, queue: Arc<Queue>) {
        // SAFETY: plain library set-up, before any other call.
        unsafe {
            let rc = ffi::ddca_init2(std::ptr::null(), ffi::DDCA_SYSLOG_NEVER, ffi::DDCA_INIT_OPTIONS_NONE, std::ptr::null_mut());
            if rc != 0 {
                eprintln!("lueur: libddcutil init: {}", ffi::rc_name(rc));
            }
            // A read after each write would double the time of a slider step.
            ffi::ddca_enable_verify(false);
        }
        loop {
            let Some(job) = queue.pop(self.echo_at) else {
                self.echo_at = None;
                for s in &mut self.screens {
                    s.echo();
                }
                continue;
            };
            match job {
                Job::Scan => {
                    self.scan();
                    self.send_displays();
                }
                Job::Refresh => {
                    for s in &mut self.screens {
                        s.read_all();
                    }
                    self.send_displays();
                }
                Job::Set { id, setting } => {
                    self.set(&id, setting);
                    self.echo_at = Some(Instant::now() + ECHO_AFTER);
                }
            }
        }
    }

    fn send_displays(&self) {
        self.replies.send(Reply::Displays(self.screens.iter().map(Screen::describe).collect()));
    }

    fn scan(&mut self) {
        for s in self.screens.drain(..) {
            // SAFETY: a handle this thread opened.
            unsafe { ffi::ddca_close_display(s.dh) };
        }
        // SAFETY: the list is freed below; drefs stay valid until the next
        // redetect, and the handles opened from them outlive that safely.
        unsafe {
            if self.detected {
                let rc = ffi::ddca_redetect_displays();
                if rc != 0 {
                    eprintln!("lueur: redetect: {}", ffi::rc_name(rc));
                }
            }
            self.detected = true;
            let mut list: *mut ffi::DisplayInfoList = std::ptr::null_mut();
            if ffi::ddca_get_display_info_list2(false, &mut list) != 0 || list.is_null() {
                return;
            }
            let infos = std::slice::from_raw_parts((*list).info.as_ptr(), (*list).ct.max(0) as usize);
            for info in infos {
                if let Some(s) = Screen::open(info) {
                    self.screens.push(s);
                }
            }
            ffi::ddca_free_display_info_list(list);
        }
    }

    fn set(&mut self, id: &str, setting: Setting) {
        let feature = setting.key();
        let Some(s) = self.screens.iter_mut().find(|s| s.id == id) else {
            self.replies.send(Reply::Failed { id: id.into(), feature, error: "no such screen".into() });
            return;
        };
        match s.apply(&setting) {
            Ok(()) => self.replies.send(Reply::Done { id: id.into(), setting }),
            Err(error) => self.replies.send(Reply::Failed { id: id.into(), feature, error }),
        }
    }
}

impl Screen {
    unsafe fn open(info: &ffi::DisplayInfo) -> Option<Screen> {
        let mut dh: DisplayHandle = std::ptr::null_mut();
        if ffi::ddca_open_display2(info.dref, true, &mut dh) != 0 {
            return None;
        }
        let mut connector = String::new();
        let mut info2: *mut ffi::DisplayInfo2 = std::ptr::null_mut();
        if ffi::ddca_get_display_info2(info.dref, &mut info2) == 0 && !info2.is_null() {
            // "card1-DP-2" -> "DP-2", the name Hyprland uses.
            let raw = ffi::field(&(*info2).drm_card_connector);
            connector = raw.split_once('-').map(|(_, c)| c.to_string()).unwrap_or(raw);
            ffi::ddca_free_display_info2(info2);
        }
        let sn = ffi::field(&info.sn);
        let mfg = ffi::field(&info.mfg_id);
        let model = ffi::field(&info.model_name);
        let id = if sn.is_empty() { format!("{mfg}-{:04x}", info.product_code) } else { format!("{mfg}-{sn}") };
        let name = if model.is_empty() { mfg.clone() } else { model };

        let mut s = Screen { id, name, connector, dh, caps: HashMap::new(), current: HashMap::new(), neutral: None, warmth: 0, echo: Vec::new() };
        s.read_caps();
        s.read_all();
        s.neutral = load_neutral(&s.id);
        s.warmth = s.measure_warmth();
        Some(s)
    }

    fn read_caps(&mut self) {
        // SAFETY: the string is malloc'd by the library and freed here; the
        // parsed struct is freed by its own function.
        unsafe {
            let mut raw: *mut std::ffi::c_char = std::ptr::null_mut();
            if ffi::ddca_get_capabilities_string(self.dh, &mut raw) != 0 || raw.is_null() {
                return;
            }
            let mut parsed: *mut ffi::Capabilities = std::ptr::null_mut();
            if ffi::ddca_parse_capabilities_string(raw, &mut parsed) == 0 && !parsed.is_null() {
                let p = &*parsed;
                let codes = std::slice::from_raw_parts(p.vcp_codes, p.vcp_code_ct.max(0) as usize);
                for c in codes {
                    let values = if c.values.is_null() {
                        Vec::new()
                    } else {
                        std::slice::from_raw_parts(c.values, c.value_ct.max(0) as usize).to_vec()
                    };
                    self.caps.insert(c.feature_code, values);
                }
                ffi::ddca_free_parsed_capabilities(parsed);
            }
            libc::free(raw.cast());
        }
    }

    fn has(&self, code: u8) -> bool {
        self.caps.contains_key(&code)
    }

    fn read(&mut self, code: u8) -> Result<(), String> {
        let mut v = NonTableValue::default();
        // SAFETY: a handle this thread opened, a struct of the right layout.
        let rc = unsafe { ffi::ddca_get_non_table_vcp_value(self.dh, code, &mut v) };
        if rc != 0 {
            return Err(ffi::rc_name(rc));
        }
        let max = u16::from_be_bytes([v.mh, v.ml]);
        let value = u16::from_be_bytes([v.sh, v.sl]);
        self.current.insert(code, Feature { max, value });
        Ok(())
    }

    fn read_all(&mut self) {
        for code in [BRIGHTNESS, CONTRAST, PRESET, INPUT, GAIN_R, GAIN_G, GAIN_B] {
            if self.has(code) {
                let _ = self.read(code);
            }
        }
    }

    fn write(&mut self, code: u8, value: u16) -> Result<(), String> {
        let [hi, lo] = value.to_be_bytes();
        // SAFETY: a handle this thread opened.
        let rc = unsafe { ffi::ddca_set_non_table_vcp_value(self.dh, code, hi, lo) };
        if rc != 0 {
            return Err(ffi::rc_name(rc));
        }
        if LEVELS.contains(&code) {
            self.echo.retain(|&(c, _)| c != code);
            self.echo.push((code, value));
        }
        if let Some(f) = self.current.get_mut(&code) {
            f.value = value;
        }
        Ok(())
    }

    /// The levels written since the last echo, once more. Best effort.
    fn echo(&mut self) {
        for (code, value) in std::mem::take(&mut self.echo) {
            let [hi, lo] = value.to_be_bytes();
            // SAFETY: a handle this thread opened.
            let _ = unsafe { ffi::ddca_set_non_table_vcp_value(self.dh, code, hi, lo) };
        }
    }

    fn percent(&self, code: u8) -> Option<u8> {
        let f = self.current.get(&code)?;
        if f.max == 0 {
            return None;
        }
        Some(((f.value as u32 * 100 + f.max as u32 / 2) / f.max as u32).min(100) as u8)
    }

    fn write_percent(&mut self, code: u8, pct: u8) -> Result<(), String> {
        if !self.has(code) {
            return Err("not supported by this screen".into());
        }
        let max = self.current.get(&code).map_or(100, |f| f.max.max(1));
        self.write(code, ((pct as u32 * max as u32 + 50) / 100) as u16)
    }

    fn gains(&self) -> Option<(u16, u16, u16)> {
        let g = |c| self.current.get(&c).map(|f| f.value);
        Some((g(GAIN_R)?, g(GAIN_G)?, g(GAIN_B)?))
    }

    fn measure_warmth(&self) -> u8 {
        let (Some((_, _, nb)), Some((_, _, b))) = (self.neutral, self.gains()) else { return 0 };
        if nb == 0 || b >= nb {
            return 0;
        }
        let share = 1.0 - b as f64 / nb as f64;
        ((share / WARM_BLUE) * 100.0).round().clamp(0.0, 100.0) as u8
    }

    fn apply(&mut self, setting: &Setting) -> Result<(), String> {
        match setting {
            Setting::Brightness(p) => self.write_percent(BRIGHTNESS, *p),
            Setting::Contrast(p) => self.write_percent(CONTRAST, *p),
            Setting::Preset(name) => {
                let code = self.code_for(PRESET, name, preset_name)?;
                self.write(PRESET, code as u16)?;
                // The gains follow the preset on most screens.
                for c in [GAIN_R, GAIN_G, GAIN_B] {
                    let _ = self.read(c);
                }
                self.warmth = self.measure_warmth();
                Ok(())
            }
            Setting::Input(name) => {
                let code = self.code_for(INPUT, name, input_name)?;
                self.write(INPUT, code as u16)
            }
            Setting::Warmth(w) => {
                let Some(now) = self.gains() else { return Err("not supported by this screen".into()) };
                let (r, g, b) = match self.neutral {
                    Some(n) => n,
                    None => {
                        // First use: the gains as they are are neutral.
                        self.neutral = Some(now);
                        save_neutral(&self.id, now);
                        now
                    }
                };
                let k = *w as f64 / 100.0;
                let g2 = (g as f64 * (1.0 - WARM_GREEN * k)).round() as u16;
                let b2 = (b as f64 * (1.0 - WARM_BLUE * k)).round() as u16;
                if now.0 != r {
                    self.write(GAIN_R, r)?;
                }
                if now.1 != g2 {
                    self.write(GAIN_G, g2)?;
                }
                if now.2 != b2 {
                    self.write(GAIN_B, b2)?;
                }
                self.warmth = *w;
                Ok(())
            }
            Setting::PowerOff => {
                let listed = self.caps.get(&POWER).ok_or("not supported by this screen")?;
                // 05 is the write-only "turn off"; 04 the plain DPM off.
                let code = if listed.contains(&0x05) { 0x05 } else { 0x04 };
                self.write(POWER, code)
            }
        }
    }

    fn code_for(&self, feature: u8, name: &str, names: fn(u8) -> String) -> Result<u8, String> {
        let listed = self.caps.get(&feature).ok_or("not supported by this screen")?;
        listed.iter().copied().find(|&c| names(c) == name).ok_or_else(|| format!("unknown value {name}"))
    }

    fn describe(&self) -> Value {
        let names = |code: u8, f: fn(u8) -> String| -> Vec<String> {
            self.caps.get(&code).map(|v| v.iter().map(|&c| f(c)).collect()).unwrap_or_default()
        };
        let current = |code: u8, f: fn(u8) -> String| self.current.get(&code).map(|v| f(v.value as u8));
        json!({
            "id": self.id,
            "name": self.name,
            "connector": self.connector,
            "brightness": self.percent(BRIGHTNESS),
            "contrast": self.percent(CONTRAST),
            "presets": names(PRESET, preset_name),
            "preset": current(PRESET, preset_name),
            "inputs": names(INPUT, input_name),
            "input": current(INPUT, input_name),
            "warmth": self.gains().map(|_| self.warmth),
            "canPowerOff": self.has(POWER),
        })
    }
}

/// MCCS names for 0x14's values.
pub fn preset_name(code: u8) -> String {
    match code {
        0x01 => "sRGB".into(),
        0x02 => "Native".into(),
        0x03 => "4000 K".into(),
        0x04 => "5000 K".into(),
        0x05 => "6500 K".into(),
        0x06 => "7500 K".into(),
        0x07 => "8200 K".into(),
        0x08 => "9300 K".into(),
        0x09 => "10000 K".into(),
        0x0a => "11500 K".into(),
        0x0b => "User 1".into(),
        0x0c => "User 2".into(),
        0x0d => "User 3".into(),
        c => format!("0x{c:02x}"),
    }
}

/// MCCS names for 0x60's values.
pub fn input_name(code: u8) -> String {
    match code {
        0x01 => "VGA-1".into(),
        0x02 => "VGA-2".into(),
        0x03 => "DVI-1".into(),
        0x04 => "DVI-2".into(),
        0x0f => "DisplayPort-1".into(),
        0x10 => "DisplayPort-2".into(),
        0x11 => "HDMI-1".into(),
        0x12 => "HDMI-2".into(),
        0x1b => "USB-C-1".into(),
        c => format!("0x{c:02x}"),
    }
}

fn state_dir() -> PathBuf {
    std::env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/state")))
        .unwrap_or_else(std::env::temp_dir)
        .join("lueur")
}

fn load_neutral(id: &str) -> Option<(u16, u16, u16)> {
    let text = std::fs::read_to_string(state_dir().join(format!("{id}.json"))).ok()?;
    let v: Value = serde_json::from_str(&text).ok()?;
    let n = v.get("neutral")?.as_array()?;
    let g = |i: usize| n.get(i)?.as_u64().map(|x| x as u16);
    Some((g(0)?, g(1)?, g(2)?))
}

fn save_neutral(id: &str, (r, g, b): (u16, u16, u16)) {
    let dir = state_dir();
    let _ = std::fs::create_dir_all(&dir);
    let _ = std::fs::write(dir.join(format!("{id}.json")), json!({ "neutral": [r, g, b] }).to_string());
}
