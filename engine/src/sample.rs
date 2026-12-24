//! One look at the machine, and the last hour of them.

use crate::files::{Kept, first_number, number, word};
use crate::sensors::{Sensors, hottest};
use crate::{Msg, nvidia::Nvidia, procs};
use std::collections::VecDeque;
use std::fmt::Write;
use std::sync::mpsc::Sender;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

/// One hour at the pace of an open dashboard, and longer when all is calm.
const HISTORY: usize = 1800;
const LOOK_AGAIN: Duration = Duration::from_secs(60);

#[derive(Clone, Copy)]
pub struct Gpu {
    pub kind: &'static str,
    pub busy: f64,
    pub temp: Option<f64>,
    pub vram: Option<f64>,
}

#[derive(Clone, Copy, Default)]
struct Ticks {
    total: u64,
    idle: u64,
}

#[derive(Clone)]
struct Sample {
    at: u64,
    json: Box<str>,
}

pub struct Watch {
    sensors: Sensors,
    found: Instant,
    stat: Option<Kept>,
    mem: Option<Kept>,
    disk: Option<Kept>,
    load: Option<Kept>,
    up: Option<Kept>,
    home: String,
    cpu: Vec<Ticks>,
    counters: [f64; 4],
    counted: Instant,
    pub nvidia: Nvidia,
    pub nvidia_every: Duration,
    procs: procs::Procs,
    history: VecDeque<Sample>,
    buf: Vec<u8>,
}

fn ticks(text: &str) -> Vec<Ticks> {
    text.lines()
        .take_while(|l| l.starts_with("cpu"))
        .map(|l| {
            // user nice system idle iowait irq softirq steal; guest time is already inside user time
            let v: Vec<u64> = l.split_whitespace().skip(1).take(8).map(|x| x.parse().unwrap_or(0)).collect();
            Ticks { total: v.iter().sum(), idle: v.iter().skip(3).take(2).sum() }
        })
        .collect()
}
fn busy(a: Ticks, b: Ticks) -> f64 {
    let total = b.total.saturating_sub(a.total) as f64;
    if total == 0.0 { 0.0 } else { (100.0 * (1.0 - b.idle.saturating_sub(a.idle) as f64 / total)).clamp(0.0, 100.0) }
}
fn field(text: &str, key: &str) -> f64 {
    text.lines().find_map(|l| first_number(l.strip_prefix(key)?)).unwrap_or(0.0)
}
fn opt(out: &mut String, key: &str, value: Option<f64>, digits: usize) {
    let _ = match value {
        Some(v) => write!(out, "\"{key}\":{v:.digits$},"),
        None => write!(out, "\"{key}\":null,"),
    };
}
/// Bytes read and written by real disks, out of /proc/diskstats.
fn disk_bytes(text: &str, disks: &[String]) -> (f64, f64) {
    let mut sum = (0.0, 0.0);
    for line in text.lines() {
        let f: Vec<&str> = line.split_whitespace().take(10).collect();
        if f.len() == 10 && disks.iter().any(|d| d == f[2]) {
            sum.0 += f[5].parse().unwrap_or(0.0) * 512.0;
            sum.1 += f[9].parse().unwrap_or(0.0) * 512.0;
        }
    }
    sum
}

impl Watch {
    pub fn new(tx: Sender<Msg>) -> Watch {
        let mut w = Watch {
            sensors: Sensors::find(),
            found: Instant::now(),
            stat: Kept::open("/proc/stat"),
            mem: Kept::open("/proc/meminfo"),
            disk: Kept::open("/proc/diskstats"),
            load: Kept::open("/proc/loadavg"),
            up: Kept::open("/proc/uptime"),
            home: std::env::var("HOME").unwrap_or_else(|_| "/".into()),
            cpu: Vec::new(),
            counters: [0.0; 4],
            counted: Instant::now(),
            nvidia: Nvidia::new(tx),
            nvidia_every: Duration::from_secs(3),
            procs: procs::Procs::new(),
            history: VecDeque::new(),
            buf: Vec::new(),
        };
        w.cpu = w.ticks();
        w.counters = w.count();
        w.glance();
        w
    }

    fn ticks(&mut self) -> Vec<Ticks> {
        self.stat.as_ref().map(|f| ticks(f.read(&mut self.buf))).unwrap_or_default()
    }
    pub fn glance(&mut self) {
        let total = self.ticks().first().map_or(0, |t| t.total);
        self.procs.scan(total);
    }
    fn count(&mut self) -> [f64; 4] {
        let sum = |files: &[Kept]| files.iter().filter_map(Kept::number).sum::<f64>();
        let (read, written) = self.disk.as_ref().map(|f| disk_bytes(f.read(&mut self.buf), &self.sensors.disks)).unwrap_or_default();
        [sum(&self.sensors.received), sum(&self.sensors.sent), read, written]
    }

    fn gpus(&mut self) -> Vec<Gpu> {
        let amd = self.sensors.amd.iter().filter_map(|c| {
            let vram = c.used.as_ref().and_then(Kept::number).zip(c.total.as_ref().and_then(Kept::number));
            Some(Gpu { kind: "AMD", busy: c.busy.number()?, temp: hottest(&c.temp), vram: vram.filter(|m| m.1 > 0.0).map(|m| 100.0 * m.0 / m.1) })
        });
        let mut all: Vec<Gpu> = amd.collect();
        if !self.sensors.nvidia.is_empty() {
            all.extend(self.nvidia.poll(&self.sensors.nvidia, self.nvidia_every));
        }
        all
    }
    /// The fullest of the system and home file systems: share used, and megabytes left.
    fn storage(&self) -> Option<(f64, f64)> {
        ["/", &self.home]
            .iter()
            .filter_map(|p| rustix::fs::statvfs(*p).ok())
            .filter_map(|s| {
                let used = s.f_blocks.saturating_sub(s.f_bfree) as f64;
                let usable = used + s.f_bavail as f64;
                (usable > 0.0).then(|| (100.0 * used / usable, s.f_bavail as f64 * s.f_frsize as f64 / 1_048_576.0))
            })
            .max_by(|a, b| a.0.total_cmp(&b.0))
    }

    /// Measures everything and returns it as a line of JSON.
    pub fn sample(&mut self, with_procs: bool) -> String {
        if self.found.elapsed() > LOOK_AGAIN {
            // Hardware comes and goes: a dock, a disk, a graphics card waking up.
            self.sensors = Sensors::find();
            self.found = Instant::now();
            self.counters = self.count();
            self.counted = Instant::now();
        }
        let at = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs());
        let now = self.ticks();
        let loads: Vec<f64> = self.cpu.iter().zip(&now).map(|(a, b)| busy(*a, *b)).collect();
        self.cpu = now;
        let mut o = String::with_capacity(4096);
        let _ = write!(o, "{{\"t\":{at},\"cpu\":{:.1},", loads.first().unwrap_or(&0.0));
        let freqs: Vec<f64> = self.sensors.freqs.iter().filter_map(Kept::number).collect();
        opt(&mut o, "mhz", (!freqs.is_empty()).then(|| freqs.iter().sum::<f64>() / freqs.len() as f64 / 1000.0), 0);
        opt(&mut o, "cpuTemp", hottest(&self.sensors.cpu), 1);

        let text = self.mem.as_ref().map_or("", |f| f.read(&mut self.buf));
        let (total, swap) = (field(text, "MemTotal:").max(1.0), field(text, "SwapTotal:"));
        let (used, swapped) = (total - field(text, "MemAvailable:"), swap - field(text, "SwapFree:"));
        let _ = write!(o, "\"ram\":{:.1},\"ramUsed\":{:.0},\"ramTotal\":{:.0},", 100.0 * used / total, used / 1024.0, total / 1024.0);
        opt(&mut o, "swap", (swap > 0.0).then(|| 100.0 * swapped / swap), 1);
        let _ = write!(o, "\"swapUsed\":{:.0},\"gpus\":[", swapped / 1024.0);
        for (i, g) in self.gpus().iter().enumerate() {
            let _ = write!(o, "{}{{\"kind\":\"{}\",", if i > 0 { "," } else { "" }, g.kind);
            opt(&mut o, "temp", g.temp, 1);
            opt(&mut o, "vram", g.vram, 0);
            let _ = write!(o, "\"busy\":{:.0}}}", g.busy);
        }
        o.push_str("],");
        opt(&mut o, "nvme", hottest(&self.sensors.nvme), 1);
        let _ = match self.storage() {
            Some((percent, free)) => write!(o, "\"disk\":{{\"percent\":{percent:.1},\"free\":{free:.0}}},"),
            None => write!(o, "\"disk\":null,"),
        };
        let charge = self.sensors.batteries.iter().find_map(|d| Some((d, number(d.join("capacity"))?)));
        if let Some((d, level)) = charge {
            let product = || Some(number(d.join("current_now"))? * number(d.join("voltage_now"))? / 1e12);
            let watts = number(d.join("power_now")).map(|w| w / 1e6).or_else(product).map(f64::abs);
            o.push_str("\"battery\":{");
            opt(&mut o, "watts", watts, 1);
            let _ = write!(o, "\"level\":{level:.0},\"discharging\":{}}},", word(d.join("status")).as_deref() == Some("Discharging"));
        } else {
            o.push_str("\"battery\":null,");
        }
        opt(&mut o, "fan", self.sensors.fans.iter().filter_map(Kept::number).reduce(f64::max), 0);

        let counters = self.count();
        let dt = self.counted.elapsed().as_secs_f64().max(0.1);
        self.counted = Instant::now();
        for (i, key) in ["down", "up", "read", "write"].iter().enumerate() {
            let _ = write!(o, "\"{key}\":{:.0},", (counters[i] - self.counters[i]).max(0.0) / dt);
        }
        self.counters = counters;
        let kept = |f: &Option<Kept>| f.as_ref().and_then(Kept::number).unwrap_or(0.0);
        let _ = write!(o, "\"load\":{:.2},\"uptime\":{:.0}", kept(&self.load), kept(&self.up));

        // The hour that is kept has the numbers, not who was running what.
        if self.history.back().is_none_or(|s| at >= s.at + 2) {
            if self.history.len() == HISTORY {
                self.history.pop_front();
            }
            self.history.push_back(Sample { at, json: format!("{o}}}").into() });
        }
        o.push_str(",\"cores\":[");
        for (i, v) in loads.iter().skip(1).enumerate() {
            let _ = write!(o, "{}{v:.0}", if i > 0 { "," } else { "" });
        }
        o.push_str("],\"procs\":[");
        if with_procs {
            let groups = self.procs.scan(self.cpu.first().map_or(0, |t| t.total));
            procs::write(&mut o, groups);
        }
        o.push_str("]}");
        o
    }

    pub fn history_json(&self) -> String {
        let from = self.history.back().map_or(0, |s| s.at.saturating_sub(3600));
        let all: Vec<&str> = self.history.iter().filter(|s| s.at >= from).map(|s| &*s.json).collect();
        format!("[{}]", all.join(","))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn load_is_what_was_not_idle() {
        let a = ticks("cpu  100 0 0 100 0 0 0 0 50 0\ncpu0 1 0 0 1 0 0 0 0 0 0\nintr 5");
        let b = ticks("cpu  130 0 0 160 10 0 0 0 80 0\ncpu0 2 0 0 1 0 0 0 0 0 0\nintr 5");
        assert_eq!(a.len(), 2);
        assert_eq!((busy(a[0], b[0]).round(), busy(a[1], b[1]), busy(a[0], a[0])), (30.0, 100.0, 0.0));
    }
    #[test]
    fn only_real_disks_count() {
        let text = " 259 0 nvme0n1 1 0 10 0 1 0 4 0 0 0 0\n 259 1 nvme0n1p1 1 0 10 0 1 0 4 0 0 0 0\n 7 0 loop0 1 0 99 0 1 0 9 0 0 0 0\n";
        assert_eq!(disk_bytes(text, &["nvme0n1".into()]), (5120.0, 2048.0));
    }
    #[test]
    fn meminfo_fields_are_whole_words() {
        assert_eq!(field("SwapCached: 9 kB\nSwapFree:   4 kB", "SwapFree:"), 4.0);
    }
    #[test]
    fn a_sample_has_every_part() {
        let mut w = Watch::new(std::sync::mpsc::channel().0);
        let s = w.sample(true);
        for key in ["t", "cpu", "cpuTemp", "ram", "swap", "gpus", "disk", "battery", "down", "write", "cores", "procs"] {
            assert!(s.contains(&format!("\"{key}\":")), "{key}");
        }
        assert!(!w.history_json().contains("procs"));
    }
}
