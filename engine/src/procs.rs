//! What the user is running, grouped by program and measured since the last look.

use std::collections::HashMap;
use std::fmt::Write;
use std::os::unix::fs::MetadataExt;
use std::rc::Rc;

const TOP: usize = 12;
const MAX_PIDS: usize = 300;

struct Proc {
    pid: i32,
    start: u64,
    ticks: u64,
    comm: Rc<str>,
    name: Rc<str>,
    protected: bool,
}

pub struct Group {
    name: Rc<str>,
    cpu: f64,
    mem: f64,
    pids: Vec<(i32, u64)>,
    paused: bool,
    protected: bool,
}

pub struct Procs {
    last: Vec<Proc>,
    total: u64,
    uid: u32,
    page: f64,
}

/// One line of /proc/<pid>/stat.
#[derive(Debug, PartialEq)]
pub struct Stat<'a> {
    pub comm: &'a str,
    pub state: u8,
    pub ticks: u64,
    pub start: u64,
}

/// The name in the middle may contain anything, so fields are counted from its last ')'.
pub fn parse_stat(text: &str) -> Option<Stat<'_>> {
    let (open, close) = (text.find('(')?, text.rfind(')')?);
    let mut f = text.get(close + 2..)?.split(' ');
    let state = *f.next()?.as_bytes().first()?;
    let user: u64 = f.nth(10)?.parse().ok()?;
    let system: u64 = f.next()?.parse().ok()?;
    Some(Stat { comm: text.get(open + 1..close)?, state, ticks: user + system, start: f.nth(6)?.parse().ok()? })
}

/// Closing one of these takes the session, or everything running inside it, down too.
pub fn protected(comm: &str) -> bool {
    const EXACT: [&str; 23] = [
        "Hyprland",
        "quickshell",
        "qs",
        "omarchy-shell",
        "(sd-pam)",
        "Xwayland",
        "wireplumber",
        "ssh-agent",
        "gpg-agent",
        "login",
        "hypridle",
        "hyprlock",
        "hyprsunset",
        "hyprpaper",
        "foot",
        "footclient",
        "alacritty",
        "kitty",
        "ghostty",
        "bash",
        "zsh",
        "fish",
        "sh",
    ];
    const PREFIX: [&str; 7] = ["systemd", "uwsm", "pipewire", "dbus-", "sshd", "polkit", "tmux"];
    EXACT.contains(&comm) || PREFIX.iter().any(|p| comm.starts_with(p)) || (comm.starts_with("xdg-") && comm.contains("portal"))
}

fn interpreter(comm: &str) -> bool {
    ["node", "bun", "deno", "ruby", "perl", "java", "bash", "sh", "zsh", "fish"].contains(&comm)
        || comm.strip_prefix("python").is_some_and(|v| v.bytes().all(|b| b.is_ascii_digit() || b == b'.'))
}

/// Letters of any alphabet, digits and a little punctuation. Names come from outside: nothing
/// that is markup, a control character or in need of escaping gets through.
fn clean(name: &str) -> String {
    let kept: String = name.chars().filter(|c| c.is_alphanumeric() || "._-+() ".contains(*c)).collect();
    let short: String = kept.trim().chars().take(32).collect();
    if short.is_empty() { "?".into() } else { short }
}

/// The kernel cuts names at 15 letters, and "python" says little about what is running. Only a
/// script's name is taken from the command line, never its arguments, which can hold secrets.
fn display_name(comm: &str, cmdline: &str) -> String {
    let base = |p: &str| p.rsplit('/').next().unwrap_or("").to_string();
    let mut args = cmdline.split('\0');
    let program = args.next().unwrap_or("");
    if interpreter(comm) {
        while let Some(a) = args.next() {
            match a {
                "-c" | "-e" | "-lc" | "-ic" => break,
                "-m" => return clean(&format!("{} ({comm})", args.next().unwrap_or(""))),
                _ if a.is_empty() || a.starts_with('-') => {}
                _ => return clean(&format!("{} ({comm})", base(a))),
            }
        }
    } else if comm.len() == 15 {
        let full = base(program.split(' ').next().unwrap_or(""));
        if full.starts_with(comm) {
            return clean(&full);
        }
    }
    clean(comm)
}

fn text(path: &str, buf: &mut Vec<u8>) -> Option<String> {
    use std::io::Read;
    buf.clear();
    std::fs::File::open(path).ok()?.take(4096).read_to_end(buf).ok()?;
    Some(String::from_utf8_lossy(buf).into_owned())
}

impl Procs {
    pub fn new() -> Procs {
        let uid = std::fs::metadata("/proc/self").map(|m| m.uid()).unwrap_or(u32::MAX);
        Procs { last: Vec::new(), total: 0, uid, page: rustix::param::page_size() as f64 / 1_048_576.0 }
    }

    /// `total` is the processor time that has passed on all cores, so shares are of the whole machine.
    pub fn scan(&mut self, total: u64) -> Vec<Group> {
        let span = if self.total > 0 { total.saturating_sub(self.total) as f64 } else { 0.0 };
        self.total = total;
        let me = std::process::id() as i32;
        let mut pids: Vec<i32> =
            std::fs::read_dir("/proc").into_iter().flatten().flatten().filter_map(|e| e.file_name().to_str()?.parse().ok()).collect();
        pids.sort_unstable();
        let mut now: Vec<Proc> = Vec::with_capacity(self.last.len() + 16);
        let mut groups: Vec<Group> = Vec::new();
        let mut index: HashMap<Rc<str>, usize> = HashMap::new();
        let mut before = self.last.iter().peekable();
        let mut buf = Vec::with_capacity(4096);
        for pid in pids {
            let dir = format!("/proc/{pid}");
            if pid == me || !std::fs::metadata(&dir).is_ok_and(|m| m.uid() == self.uid) {
                continue;
            }
            let (Some(line), Some(statm)) = (text(&format!("{dir}/stat"), &mut buf), text(&format!("{dir}/statm"), &mut buf)) else { continue };
            let Some(st) = parse_stat(&line).filter(|s| !b"ZX".contains(&s.state)) else { continue };
            let mut pages = statm.split(' ').skip(1).filter_map(|x| x.parse::<f64>().ok());
            let (Some(resident), Some(shared)) = (pages.next(), pages.next()) else { continue };

            // Both lists are in order of id, so last time's is walked alongside.
            while before.next_if(|p| p.pid < pid).is_some() {}
            let was = before.peek().filter(|p| p.pid == pid && p.start == st.start);
            let (comm, name, protected) = match was {
                Some(p) if &*p.comm == st.comm => (p.comm.clone(), p.name.clone(), p.protected),
                _ => {
                    let cmdline = text(&format!("{dir}/cmdline"), &mut buf).unwrap_or_default();
                    (st.comm.into(), display_name(st.comm, &cmdline).into(), protected(st.comm))
                }
            };
            let i = *index.entry(name.clone()).or_insert_with(|| {
                groups.push(Group { name: name.clone(), cpu: 0.0, mem: 0.0, pids: Vec::new(), paused: true, protected: false });
                groups.len() - 1
            });
            let g = &mut groups[i];
            if let Some(p) = was.filter(|_| span > 0.0) {
                g.cpu += 100.0 * st.ticks.saturating_sub(p.ticks) as f64 / span;
            }
            g.mem += (resident - shared).max(0.0) * self.page; // its own memory, without shared pages
            g.pids.push((pid, st.start));
            g.paused &= st.state == b'T';
            g.protected |= protected;
            now.push(Proc { pid, start: st.start, ticks: st.ticks, comm, name, protected });
        }
        self.last = now;
        groups
    }
}

/// The heaviest by processor and by memory, and whatever is paused.
pub fn write(out: &mut String, mut groups: Vec<Group>) {
    let mut keep = vec![false; groups.len()];
    groups.sort_by(|a, b| b.mem.total_cmp(&a.mem));
    keep.iter_mut().take(TOP).for_each(|k| *k = true);
    let mut order: Vec<usize> = (0..groups.len()).collect();
    order.sort_by(|a, b| groups[*b].cpu.total_cmp(&groups[*a].cpu));
    order.iter().take(TOP).for_each(|i| keep[*i] = true);
    (0..groups.len()).filter(|i| groups[*i].paused).take(TOP).for_each(|i| keep[i] = true);
    for (n, i) in order.into_iter().filter(|i| keep[*i]).enumerate() {
        let g = &groups[i];
        let _ = write!(
            out,
            "{}{{\"name\":\"{}\",\"cpu\":{:.1},\"mem\":{:.0},\"paused\":{},\"protected\":{},\"pids\":[",
            if n > 0 { "," } else { "" },
            g.name,
            g.cpu.min(100.0),
            g.mem,
            g.paused,
            g.protected
        );
        for (k, (pid, start)) in g.pids.iter().take(MAX_PIDS).enumerate() {
            let _ = write!(out, "{}[{pid},{start}]", if k > 0 { "," } else { "" });
        }
        out.push_str("]}");
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_name_with_parentheses_and_spaces() {
        let line = format!("12 (a) R (b c) S {}7 3 {}999 {}", "0 ".repeat(10), "0 ".repeat(6), "0 ".repeat(20));
        assert_eq!(parse_stat(&line), Some(Stat { comm: "a) R (b c", state: b'S', ticks: 10, start: 999 }));
        for bad in ["", "12", "12 (x)", ")(", "12 (x) S 1 2"] {
            assert_eq!(parse_stat(bad), None);
        }
    }
    #[test]
    fn names_say_what_is_running() {
        assert_eq!(display_name("python3", "python3\0-u\0/x/render.py\0--key\0secret\0"), "render.py (python3)");
        assert_eq!(display_name("python3", "python3\0-m\0http.server\0"), "http.server (python3)");
        assert_eq!(display_name("bash", "bash\0-c\0secret stuff\0"), "bash");
        assert_eq!(display_name("T3-Code.AppImag", "/opt/T3-Code.AppImage\0--x"), "T3-Code.AppImage");
        assert_eq!(display_name("chromium", "/usr/lib/chromium/chromium --type=renderer"), "chromium");
    }
    #[test]
    fn names_cannot_carry_markup_or_break_json() {
        assert_eq!(clean("<img src=\"x\">\\\n"), "img srcx");
        assert_eq!(clean("a\u{202e}b"), "ab");
        assert_eq!(clean("\"\""), "?");
        assert_eq!(clean("Телеграм"), "Телеграм");
    }
    #[test]
    fn the_session_is_protected() {
        for name in ["Hyprland", "systemd", "pipewire-pulse", "xdg-desktop-portal", "bash"] {
            assert!(protected(name), "{name}");
        }
        assert!(!protected("chromium") && !protected("shotcut"));
    }
    #[test]
    fn this_test_finds_itself_running() {
        let mut p = Procs::new();
        p.scan(1);
        let mut out = String::new();
        write(&mut out, p.scan(1000));
        assert!(!out.contains(&format!("[{},", std::process::id())), "it leaves itself out");
        assert_eq!(p.total, 1000);
    }
}
