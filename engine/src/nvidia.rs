//! NVIDIA cards answer only through their own tool. Asking keeps the card awake, so it is
//! asked only when already awake, and rarely once it has nothing to do.

use crate::{Msg, files::word, sample::Gpu};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::sync::mpsc::Sender;
use std::time::{Duration, Instant};

pub struct Nvidia {
    tx: Sender<Msg>,
    value: Option<Gpu>,
    asked: Option<Instant>,
    failed: bool,
    idle: u32,
    asking: bool,
}

impl Nvidia {
    pub fn new(tx: Sender<Msg>) -> Nvidia {
        Nvidia { tx, value: None, asked: None, failed: false, idle: 0, asking: false }
    }

    /// Each answer costs some 30 ms of processor, more than everything else here together, so
    /// how often is up to whoever is looking.
    pub fn poll(&mut self, cards: &[PathBuf], every: Duration) -> Option<Gpu> {
        let rest = Duration::from_secs(if self.failed {
            60
        } else if self.idle >= 3 {
            30
        } else {
            0
        });
        if !cards.iter().any(|c| word(c.join("power/runtime_status")).is_none_or(|s| s == "active")) {
            (self.value, self.idle) = (None, 0);
            return None;
        }
        if !self.asking && self.asked.is_none_or(|t| t.elapsed() >= every.max(rest)) {
            let tx = self.tx.clone();
            // Off the main loop: a card that is waking up can take seconds to answer.
            self.asking = std::thread::Builder::new().stack_size(128 * 1024).spawn(move || drop(tx.send(Msg::Nvidia(ask())))).is_ok();
        }
        self.value
    }

    pub fn answer(&mut self, value: Option<Gpu>) {
        self.asking = false;
        self.idle = if value.is_some_and(|g| g.busy == 0.0) { self.idle + 1 } else { 0 };
        self.failed = value.is_none();
        self.asked = Some(Instant::now());
        self.value = value;
    }
}

fn ask() -> Option<Gpu> {
    let out = Command::new("nvidia-smi")
        .args(["--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total", "--format=csv,noheader,nounits"])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()?;
    parse(std::str::from_utf8(&out.stdout).ok()?)
}

/// The busiest card out of nvidia-smi's lines.
fn parse(text: &str) -> Option<Gpu> {
    let row = |line: &str| {
        let v: Vec<Option<f64>> = line.split(',').map(|x| x.trim().parse().ok()).collect();
        let [busy, temp, used, total] = v[..] else { return None };
        Some(Gpu { kind: "NVIDIA", busy: busy?, temp, vram: used.zip(total).filter(|m| m.1 > 0.0).map(|m| 100.0 * m.0 / m.1) })
    };
    text.lines().filter_map(row).max_by(|a, b| a.busy.total_cmp(&b.busy))
}

#[cfg(test)]
mod tests {
    use super::parse;

    #[test]
    fn reads_the_busiest_card() {
        let g = parse("3, 50, 10, 4096\n37, 61, 1024, 4096\n").unwrap();
        assert_eq!((g.busy, g.temp, g.vram), (37.0, Some(61.0), Some(25.0)));
    }
    #[test]
    fn a_card_that_does_not_say_is_left_out() {
        assert!(parse("[N/A], 61, 1, 2").is_none());
        assert!(parse("NVIDIA-SMI has failed").is_none());
        assert_eq!(parse("5, [N/A], [N/A], 0").unwrap().temp, None);
    }
}
