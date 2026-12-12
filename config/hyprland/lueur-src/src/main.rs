//! Lueur: external screens' settings over DDC/CI, behind the bar.
//!
//! The main thread is blocked in poll(2) on:
//!   - the socket at $XDG_RUNTIME_DIR/lueur.sock and its clients;
//!   - the kernel's uevents (netlink), for screens plugged or unplugged;
//!   - a pipe the DDC thread writes to when it has an answer (ddc.rs).
//! poll only gets a timeout while a rescan waits for a screen to settle.
//!
//! The socket speaks JSON lines, like Manette's and Balise's.
//!   pushed:   {"event":"displays","displays":[…]}   on connect, after a scan or a refresh
//!             {"event":"changed","id":"…","feature":"brightness","value":60}
//!             {"event":"error","id":"…","feature":"…","error":"…"}
//!   accepted: {"cmd":"set","id":"…","feature":"brightness|contrast|warmth","value":0-100}
//!             {"cmd":"set","id":"…","feature":"preset|input","value":"6500 K"}
//!             {"cmd":"set","id":"…","feature":"power","value":"off"}
//!             {"cmd":"refresh"}   read every screen again (the drawer opened)
//!             {"cmd":"rescan"}    look for screens again
//! "id" may be left out, or be a connector name ("DP-2"), when that is
//! unambiguous.

mod ddc;
mod ffi;

use std::fs::File;
use std::io::{self, BufRead, BufReader, ErrorKind, Read, Write};
use std::os::fd::{AsRawFd, FromRawFd, RawFd};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use serde_json::{json, Value};

use ddc::{Job, Queue, Replies, Reply, Setting};

/// A screen just plugged in answers DDC only after a moment; one that is
/// switching inputs, or waking, takes longer: look twice.
const SETTLE: [Duration; 2] = [Duration::from_millis(1500), Duration::from_secs(6)];

struct Client {
    id: u64,
    stream: UnixStream,
    inbox: Vec<u8>,
}

struct Daemon {
    listener: UnixListener,
    uevents: RawFd,
    wake: File,
    clients: Vec<Client>,
    next_client: u64,
    queue: Arc<Queue>,
    replies: Arc<Replies>,
    /// The last list the DDC thread sent, values kept up to date.
    displays: Vec<Value>,
    scanned: bool,
    rescan_at: Vec<Instant>,
}

fn socket_path() -> PathBuf {
    let dir = std::env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(std::env::temp_dir);
    dir.join("lueur.sock")
}

const USAGE: &str = "usage: lueur                          runs the daemon (see lueur.service)
       lueur list                     the screens and their settings
       lueur set FEATURE VALUE [ID]   brightness|contrast|warmth 0-100,
                                      preset|input NAME, power off
       lueur refresh                  read every screen again";

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let result = match args.first().map(String::as_str) {
        None => run(),
        Some("--version" | "-V") => {
            println!("lueur {}", env!("CARGO_PKG_VERSION"));
            Ok(())
        }
        Some("list") => client_list(),
        Some("refresh") => client_send(json!({ "cmd": "refresh" }), false),
        Some("set") if args.len() >= 3 => {
            let value = args[2].parse::<u64>().map(Value::from).unwrap_or_else(|_| Value::from(args[2].clone()));
            let mut cmd = json!({ "cmd": "set", "feature": args[1], "value": value });
            if let Some(id) = args.get(3) {
                cmd["id"] = json!(id);
            }
            client_send(cmd, true)
        }
        _ => {
            eprintln!("{USAGE}");
            std::process::exit(2);
        }
    };
    if let Err(e) = result {
        eprintln!("lueur: {e}");
        std::process::exit(1);
    }
}

fn run() -> io::Result<()> {
    let path = socket_path();
    if UnixStream::connect(&path).is_ok() {
        return Err(io::Error::new(ErrorKind::AddrInUse, "already running"));
    }
    let _ = std::fs::remove_file(&path);
    let listener = UnixListener::bind(&path)?;
    listener.set_nonblocking(true)?;

    let mut pipe = [0; 2];
    // SAFETY: a fresh pipe, both ends owned by File below.
    if unsafe { libc::pipe2(pipe.as_mut_ptr(), libc::O_NONBLOCK | libc::O_CLOEXEC) } < 0 {
        return Err(io::Error::last_os_error());
    }
    let (wake, wake_tx) = unsafe { (File::from_raw_fd(pipe[0]), File::from_raw_fd(pipe[1])) };

    let queue = Arc::new(Queue::default());
    let replies = Arc::new(Replies { list: Mutex::new(Vec::new()), pipe: wake_tx });
    ddc::spawn(queue.clone(), replies.clone());
    queue.push(Job::Scan);

    let mut d = Daemon {
        listener,
        uevents: open_uevents().unwrap_or(-1),
        wake,
        clients: Vec::new(),
        next_client: 1,
        queue,
        replies,
        displays: Vec::new(),
        scanned: false,
        rescan_at: Vec::new(),
    };
    d.run()
}

/// The kernel's uevent broadcast: unprivileged processes may listen.
fn open_uevents() -> io::Result<RawFd> {
    // SAFETY: plain socket calls on a zeroed sockaddr_nl.
    unsafe {
        let fd = libc::socket(libc::AF_NETLINK, libc::SOCK_DGRAM | libc::SOCK_NONBLOCK | libc::SOCK_CLOEXEC, libc::NETLINK_KOBJECT_UEVENT);
        if fd < 0 {
            return Err(io::Error::last_os_error());
        }
        let mut addr: libc::sockaddr_nl = std::mem::zeroed();
        addr.nl_family = libc::AF_NETLINK as libc::sa_family_t;
        addr.nl_groups = 1;
        let len = std::mem::size_of::<libc::sockaddr_nl>() as libc::socklen_t;
        if libc::bind(fd, (&addr as *const libc::sockaddr_nl).cast(), len) < 0 {
            let e = io::Error::last_os_error();
            libc::close(fd);
            return Err(e);
        }
        Ok(fd)
    }
}

impl Daemon {
    fn run(&mut self) -> io::Result<()> {
        let mut fds: Vec<libc::pollfd> = Vec::new();
        loop {
            fds.clear();
            let pfd = |fd: RawFd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 };
            fds.push(pfd(self.wake.as_raw_fd()));
            fds.push(pfd(self.listener.as_raw_fd()));
            fds.push(pfd(self.uevents));
            fds.extend(self.clients.iter().map(|c| pfd(c.stream.as_raw_fd())));

            let timeout = match self.rescan_at.iter().min() {
                Some(t) => t.saturating_duration_since(Instant::now()).as_millis() as i32 + 1,
                None => -1,
            };
            // SAFETY: fds is a live, correctly sized array of pollfd.
            let n = unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as libc::nfds_t, timeout) };
            if n < 0 {
                let e = io::Error::last_os_error();
                if e.kind() == ErrorKind::Interrupted {
                    continue;
                }
                return Err(e);
            }

            let now = Instant::now();
            if self.rescan_at.iter().any(|t| now >= *t) {
                self.rescan_at.retain(|t| now < *t);
                self.queue.push(Job::Scan);
            }

            let ready_clients: Vec<u64> = (0..self.clients.len())
                .filter(|&i| fds[3 + i].revents != 0)
                .map(|i| self.clients[i].id)
                .collect();
            for id in ready_clients {
                let Some(i) = self.clients.iter().position(|c| c.id == id) else { continue };
                if !self.read_client(i) {
                    self.clients.retain(|c| c.id != id);
                }
            }
            if fds[0].revents != 0 {
                self.read_replies();
            }
            if fds[1].revents != 0 {
                self.accept();
            }
            if fds[2].revents != 0 {
                self.read_uevents();
            }
        }
    }

    fn read_replies(&mut self) {
        let mut buf = [0u8; 256];
        while matches!((&self.wake).read(&mut buf), Ok(n) if n > 0) {}
        let replies: Vec<Reply> = std::mem::take(&mut *self.replies.list.lock().unwrap());
        for r in replies {
            match r {
                Reply::Displays(list) => {
                    self.displays = list;
                    self.scanned = true;
                    let msg = self.displays_msg();
                    self.broadcast(&msg);
                }
                Reply::Done { id, setting } => {
                    let feature = setting.key();
                    let value = setting.value();
                    if let Some(d) = self.displays.iter_mut().find(|d| d["id"] == id.as_str()) {
                        if setting != Setting::PowerOff {
                            d[feature] = value.clone();
                        }
                    }
                    self.broadcast(&json!({ "event": "changed", "id": id, "feature": feature, "value": value }));
                }
                Reply::Failed { id, feature, error } => {
                    self.broadcast(&json!({ "event": "error", "id": id, "feature": feature, "error": error }));
                }
            }
        }
    }

    fn read_uevents(&mut self) {
        let mut buf = [0u8; 8192];
        loop {
            // SAFETY: reading into a local buffer of the given length.
            let n = unsafe { libc::recv(self.uevents, buf.as_mut_ptr().cast(), buf.len(), 0) };
            if n <= 0 {
                return;
            }
            let msg = &buf[..n as usize];
            let has = |needle: &[u8]| msg.split(|&b| b == 0).any(|f| f == needle);
            // A connector changed on a graphics card: plugged, unplugged, woken.
            if has(b"SUBSYSTEM=drm") && has(b"HOTPLUG=1") {
                let now = Instant::now();
                self.rescan_at = SETTLE.iter().map(|d| now + *d).collect();
            }
        }
    }

    fn displays_msg(&self) -> Value {
        json!({ "event": "displays", "displays": self.displays })
    }

    fn accept(&mut self) {
        while let Ok((stream, _)) = self.listener.accept() {
            if stream.set_nonblocking(true).is_err() {
                continue;
            }
            let id = self.next_client;
            self.next_client += 1;
            self.clients.push(Client { id, stream, inbox: Vec::new() });
            // Before the first scan ends, the client gets the list then.
            if self.scanned {
                let msg = self.displays_msg();
                self.send_to(id, &msg);
            }
        }
    }

    /// The screen a command names: its id, its connector, or the only one.
    fn resolve(&self, wanted: Option<&str>) -> Result<String, String> {
        let ids = |d: &Value| d["id"].as_str().map(str::to_string);
        match wanted {
            Some(w) => self
                .displays
                .iter()
                .find(|d| d["id"] == w || d["connector"] == w)
                .and_then(ids)
                .ok_or_else(|| format!("no screen {w}")),
            None if self.displays.len() == 1 => Ok(ids(&self.displays[0]).unwrap_or_default()),
            None if self.displays.is_empty() => Err("no screen answers DDC/CI".into()),
            None => Err("several screens: name one".into()),
        }
    }

    /// False when the client has gone.
    fn read_client(&mut self, i: usize) -> bool {
        let mut buf = [0u8; 1024];
        // A client may send its command and hang up at once (`lueur
        // refresh`): what it sent still counts.
        let mut gone = false;
        loop {
            match self.clients[i].stream.read(&mut buf) {
                Ok(0) => {
                    gone = true;
                    break;
                }
                Ok(n) => self.clients[i].inbox.extend_from_slice(&buf[..n]),
                Err(e) if e.kind() == ErrorKind::WouldBlock => break,
                Err(e) if e.kind() == ErrorKind::Interrupted => continue,
                Err(_) => {
                    gone = true;
                    break;
                }
            }
        }
        let client = self.clients[i].id;
        while let Some(nl) = self.clients[i].inbox.iter().position(|&b| b == b'\n') {
            let line: Vec<u8> = self.clients[i].inbox.drain(..=nl).collect();
            let Ok(cmd) = serde_json::from_slice::<Value>(&line) else { continue };
            match cmd["cmd"].as_str() {
                Some("set") => {
                    let feature = cmd["feature"].as_str().unwrap_or("");
                    let Some(setting) = Setting::parse(feature, &cmd["value"]) else {
                        self.send_to(client, &json!({ "event": "error", "feature": feature, "error": "bad feature or value" }));
                        continue;
                    };
                    match self.resolve(cmd["id"].as_str()) {
                        Ok(id) => self.queue.push(Job::Set { id, setting }),
                        Err(error) => self.send_to(client, &json!({ "event": "error", "feature": feature, "error": error })),
                    }
                }
                Some("refresh") => self.queue.push(Job::Refresh),
                Some("rescan") => self.queue.push(Job::Scan),
                _ => {}
            }
        }
        // A client that never ends its line does not get to grow forever.
        !gone && self.clients.get(i).is_some_and(|c| c.inbox.len() <= 64 * 1024)
    }

    fn send_to(&mut self, id: u64, msg: &Value) {
        let mut line = msg.to_string();
        line.push('\n');
        let failed = self
            .clients
            .iter_mut()
            .find(|c| c.id == id)
            .is_some_and(|c| c.stream.write_all(line.as_bytes()).is_err());
        if failed {
            self.clients.retain(|c| c.id != id);
        }
    }

    fn broadcast(&mut self, msg: &Value) {
        let ids: Vec<u64> = self.clients.iter().map(|c| c.id).collect();
        for id in ids {
            self.send_to(id, msg);
        }
    }
}

// ---- the command line, a client of the socket ----------------------------

fn connect() -> io::Result<BufReader<UnixStream>> {
    let stream = UnixStream::connect(socket_path())
        .map_err(|e| io::Error::new(e.kind(), format!("{e} (is lueur.service running?)")))?;
    stream.set_read_timeout(Some(Duration::from_secs(10)))?;
    Ok(BufReader::new(stream))
}

fn next_event(r: &mut BufReader<UnixStream>) -> io::Result<Value> {
    let mut line = String::new();
    if r.read_line(&mut line)? == 0 {
        return Err(io::Error::new(ErrorKind::UnexpectedEof, "lueur closed the connection"));
    }
    serde_json::from_str(&line).map_err(|e| io::Error::new(ErrorKind::InvalidData, e))
}

fn client_list() -> io::Result<()> {
    let mut r = connect()?;
    loop {
        let ev = next_event(&mut r)?;
        if ev["event"] == "displays" {
            let list = ev["displays"].as_array().cloned().unwrap_or_default();
            if list.is_empty() {
                println!("No screen answers DDC/CI.");
            }
            for d in list {
                print_display(&d);
            }
            return Ok(());
        }
    }
}

fn print_display(d: &Value) {
    let s = |k: &str| d[k].as_str().unwrap_or("").to_string();
    let n = |k: &str| d[k].as_u64().map_or("—".into(), |v| format!("{v} %"));
    println!("{}  {}  ({})", s("name"), s("connector"), s("id"));
    println!("  Brightness  {}", n("brightness"));
    println!("  Contrast    {}", n("contrast"));
    if d["warmth"].is_u64() {
        println!("  Warmth      {}", n("warmth"));
    }
    let list = |k: &str| d[k].as_array().map(|a| a.iter().filter_map(Value::as_str).collect::<Vec<_>>().join(", ")).unwrap_or_default();
    if !list("presets").is_empty() {
        println!("  Preset      {}   [{}]", s("preset"), list("presets"));
    }
    if !list("inputs").is_empty() {
        println!("  Input       {}   [{}]", s("input"), list("inputs"));
    }
}

fn client_send(cmd: Value, wait: bool) -> io::Result<()> {
    let mut r = connect()?;
    let mut line = cmd.to_string();
    line.push('\n');
    r.get_mut().write_all(line.as_bytes())?;
    if !wait {
        return Ok(());
    }
    let feature = cmd["feature"].clone();
    loop {
        let ev = next_event(&mut r)?;
        if ev["feature"] != feature {
            continue;
        }
        match ev["event"].as_str() {
            Some("changed") => return Ok(()),
            Some("error") => {
                return Err(io::Error::other(ev["error"].as_str().unwrap_or("failed").to_string()));
            }
            _ => {}
        }
    }
}
