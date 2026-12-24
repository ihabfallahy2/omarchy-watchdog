//! The dashboard: a page and its live samples, for this computer only.
//!
//! It listens on 127.0.0.1 while a page is open. Its address holds a random key, because
//! other users of the same computer can reach that port too. It never acts on the machine.

use crate::Msg;
use std::fmt::Write as _;
use std::io::{Read, Write};
use std::net::{Ipv4Addr, SocketAddr, TcpListener, TcpStream};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Sender, sync_channel};
use std::sync::{Arc, Mutex};
use std::time::Duration;

const PORT: u16 = 47831;
/// Name, file and kind. The first of the two figures.js that exists wins: own/ is for the user's own.
const FILES: [(&str, &str, &str); 5] = [
    ("", "dashboard/index.html", "text/html"),
    ("app.js", "dashboard/app.js", "text/javascript"),
    ("Model.js", "ui/Model.js", "text/javascript"),
    ("figures.js", "own/figures.js", "text/javascript"),
    ("figures.js", "ui/figures.js", "text/javascript"),
];

struct Shared {
    root: PathBuf,
    host: String,
    key: String,
    setup: Mutex<[String; 3]>,
    tx: Mutex<Sender<Msg>>,
    closed: AtomicBool,
}

pub struct Server {
    pub url: String,
    addr: SocketAddr,
    shared: Arc<Shared>,
}

fn key() -> Option<String> {
    let mut b = [0u8; 16];
    std::fs::File::open("/dev/urandom").ok()?.read_exact(&mut b).ok()?;
    Some(b.iter().fold(String::new(), |mut s, x| {
        let _ = write!(s, "{x:02x}");
        s
    }))
}

/// Only letters and dashes: these words end up in file names and JSON.
fn plain(word: Option<&String>, fallback: &str) -> String {
    word.filter(|w| w.len() < 16 && w.bytes().all(|b| b.is_ascii_alphabetic() || b == b'-')).cloned().unwrap_or(fallback.into())
}

/// The theme's `name = "#rrggbb"` lines.
fn colors(toml: &str) -> String {
    let color = |l: &str| {
        let (k, v) = l.split_once('=')?;
        let (k, v) = (k.trim(), v.split('"').nth(1)?);
        let hex = v.len() == 7 && v.starts_with('#') && v[1..].bytes().all(|b| b.is_ascii_hexdigit());
        let fine = (hex || v == "dark" || v == "light") && k.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_');
        fine.then(|| format!("\"{k}\":\"{v}\""))
    };
    toml.lines().filter_map(color).collect::<Vec<_>>().join(",")
}

impl Server {
    pub fn start(root: &str, tx: Sender<Msg>) -> Option<Server> {
        let listener = TcpListener::bind((Ipv4Addr::LOCALHOST, PORT)).or_else(|_| TcpListener::bind((Ipv4Addr::LOCALHOST, 0))).ok()?;
        let (addr, key) = (listener.local_addr().ok()?, key()?);
        let shared = Arc::new(Shared {
            root: root.into(),
            host: addr.to_string(),
            setup: Mutex::new(["en".into(), "normal".into(), "orbit".into()]),
            tx: Mutex::new(tx),
            closed: AtomicBool::new(false),
            key,
        });
        let own = shared.clone();
        let accept = move || {
            for stream in listener.incoming() {
                if own.closed.load(Ordering::Relaxed) {
                    return;
                }
                let Ok(stream) = stream else { continue };
                let own = own.clone();
                let _ = std::thread::Builder::new().stack_size(256 * 1024).spawn(move || own.answer(stream));
            }
        };
        std::thread::Builder::new().stack_size(64 * 1024).spawn(accept).ok()?;
        Some(Server { url: format!("http://{addr}/{}/", shared.key), addr, shared })
    }
    pub fn setup(&self, words: &[String]) {
        if let Ok(mut s) = self.shared.setup.lock() {
            *s = [plain(words.first(), "en"), plain(words.get(1), "normal"), plain(words.get(2), "orbit")];
        }
    }
}
impl Drop for Server {
    fn drop(&mut self) {
        self.shared.closed.store(true, Ordering::Relaxed);
        let _ = TcpStream::connect(self.addr); // wakes the listener so that it sees it
    }
}

impl Shared {
    fn setup_json(&self) -> String {
        let [lang, sensitivity, figure] = self.setup.lock().map(|s| s.clone()).unwrap_or_default();
        let catalog = |file: String| std::fs::read_to_string(self.root.join(file)).unwrap_or_else(|_| "{}".into());
        let codes = ["en", lang.split('-').next().unwrap_or("en"), &lang];
        let strings: Vec<_> = ["i18n", "own/i18n"].iter().flat_map(|dir| codes.map(|code| catalog(format!("{dir}/{code}.json")))).collect();
        let theme = std::env::var("HOME").map(|h| Path::new(&h).join(".local/state/omarchy/current/theme/colors.toml"));
        let toml = theme.ok().and_then(|t| std::fs::read_to_string(t).ok()).unwrap_or_default();
        format!(
            "{{\"lang\":\"{lang}\",\"sensitivity\":\"{sensitivity}\",\"figure\":\"{figure}\",\"colors\":{{{}}},\"strings\":[{}]}}",
            colors(&toml),
            strings.join(",")
        )
    }

    fn answer(&self, mut stream: TcpStream) {
        let _ = stream.set_read_timeout(Some(Duration::from_secs(5)));
        let _ = stream.set_write_timeout(Some(Duration::from_secs(10)));
        let (mut head, mut b) = (Vec::new(), [0u8; 1024]);
        while !head.windows(4).any(|w| w == b"\r\n\r\n") {
            match stream.read(&mut b) {
                Ok(n) if n > 0 && head.len() < 16384 => head.extend_from_slice(&b[..n]),
                _ => return,
            }
        }
        let head = String::from_utf8_lossy(&head);
        let path = head.strip_prefix("GET /").and_then(|r| r.split([' ', '?']).next()).unwrap_or("");
        let host = head.lines().filter_map(|l| l.split_once(':')).find(|h| h.0.eq_ignore_ascii_case("host")).map_or("", |h| h.1.trim());
        // Another site could point its own name at 127.0.0.1; only our own is answered.
        let page = path.split_once('/').filter(|p| host == self.host && p.0 == self.key).map(|p| p.1);
        let _ = match page {
            Some("events") => self.stream(stream),
            Some("setup.json") => reply(&mut stream, "200 OK", "application/json", self.setup_json().as_bytes()),
            Some(p) => match FILES.iter().filter(|f| f.0 == p).find_map(|f| Some((f.2, std::fs::read_to_string(self.root.join(f.1)).ok()?))) {
                Some((kind, text)) => reply(&mut stream, "200 OK", kind, text.trim_start_matches(".pragma library").as_bytes()),
                None => reply(&mut stream, "404 Not Found", "text/plain", b""),
            },
            None => reply(&mut stream, "403 Forbidden", "text/plain", b""),
        };
    }

    fn stream(&self, mut stream: TcpStream) -> std::io::Result<()> {
        let (tx, rx) = sync_channel(30);
        let joined = self.tx.lock().is_ok_and(|main| main.send(Msg::Join(tx)).is_ok());
        stream.write_all(b"HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n")?;
        // Ends when the page closes (a write fails) or the engine does (the channel closes).
        while let Some(event) = joined.then(|| rx.recv().ok()).flatten() {
            stream.write_all(event.as_bytes())?;
        }
        Ok(())
    }
}

fn reply(stream: &mut TcpStream, status: &str, kind: &str, body: &[u8]) -> std::io::Result<()> {
    write!(
        stream,
        "HTTP/1.1 {status}\r\nContent-Type: {kind}; charset=utf-8\r\nContent-Length: {}\r\nCache-Control: no-store\r\nConnection: close\r\n\
         X-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\n\
         Content-Security-Policy: default-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'\r\n\r\n",
        body.len()
    )?;
    stream.write_all(body)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn get(s: &Server, path: &str, host: &str) -> String {
        let mut c = TcpStream::connect(s.addr).unwrap();
        write!(c, "GET {path} HTTP/1.1\r\nHost: {host}\r\n\r\n").unwrap();
        let mut out = String::new();
        c.read_to_string(&mut out).unwrap();
        out
    }

    #[test]
    fn answers_only_with_its_key_and_its_own_name() {
        let s = Server::start("..", std::sync::mpsc::channel().0).unwrap();
        s.setup(&["es".into(), "../../x".into(), "gem".into()]);
        let (host, root) = (s.addr.to_string(), format!("/{}/", s.shared.key));
        assert!(get(&s, &root, &host).contains("200 OK"));
        assert!(get(&s, &root, "evil.example").contains("403"));
        assert!(get(&s, "/", &host).contains("403"));
        assert!(get(&s, &format!("{root}../manifest.json"), &host).contains("404"));
        let setup = get(&s, &format!("{root}setup.json"), &host);
        assert!(setup.contains("\"sensitivity\":\"normal\",\"figure\":\"gem\"") && setup.contains("Todo en calma"));
        assert!(!get(&s, &format!("{root}Model.js"), &host).contains(".pragma"));
        let addr = s.addr;
        drop(s);
        std::thread::sleep(Duration::from_millis(100));
        assert!(TcpStream::connect(addr).is_err(), "it stops listening");
    }
    #[test]
    fn a_theme_can_only_bring_colors() {
        assert_eq!(colors("mode = \"dark\"\naccent = \"#e15a48\" # x\nbad = \"</script>\"\n[a]\n"), "\"mode\":\"dark\",\"accent\":\"#e15a48\"");
    }
}
