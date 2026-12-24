//! Finds this machine's sensors: whichever it has, from any maker.

use crate::files::{Kept, list, name, number, word};
use std::path::{Path, PathBuf};

#[derive(Default)]
pub struct Sensors {
    pub cpu: Option<Kept>,
    pub nvme: Vec<Kept>,
    pub fans: Vec<Kept>,
    pub freqs: Vec<Kept>,
    pub received: Vec<Kept>,
    pub sent: Vec<Kept>,
    pub disks: Vec<String>,
    pub batteries: Vec<PathBuf>,
    pub amd: Vec<Amd>,
    pub nvidia: Vec<PathBuf>,
}

pub struct Amd {
    pub busy: Kept,
    pub used: Option<Kept>,
    pub total: Option<Kept>,
    pub temp: Option<Kept>,
}

const CPU_CHIPS: [&str; 6] = ["k10temp", "zenpower", "coretemp", "cpu_thermal", "cpu-thermal", "acpitz"];
const CPU_LABELS: [&str; 3] = ["Tctl", "Tdie", "Package id 0"];

fn matching(dir: &Path, start: &str, end: &str) -> Vec<PathBuf> {
    list(dir).into_iter().filter(|p| name(p).starts_with(start) && name(p).ends_with(end)).collect()
}

/// The whole processor's temperature if it is labelled, else the chip's first one.
fn cpu_file(chip: &Path) -> Option<Kept> {
    let labelled = matching(chip, "temp", "_label").into_iter().find(|l| CPU_LABELS.contains(&word(l).unwrap_or_default().as_str()));
    let input = labelled.map(|l| chip.join(name(&l).replace("_label", "_input")));
    Kept::open(input.unwrap_or_else(|| chip.join("temp1_input")))
}

impl Sensors {
    pub fn find() -> Sensors {
        let mut s = Sensors::default();
        let chips: Vec<(String, PathBuf)> = list("/sys/class/hwmon").into_iter().map(|d| (word(d.join("name")).unwrap_or_default(), d)).collect();
        s.cpu = CPU_CHIPS.iter().find_map(|kind| chips.iter().filter(|c| c.0 == *kind).find_map(|c| cpu_file(&c.1)));
        for (kind, dir) in &chips {
            if kind == "nvme" {
                s.nvme.extend(Kept::open(dir.join("temp1_input")));
            }
            s.fans.extend(matching(dir, "fan", "_input").iter().filter_map(Kept::open));
        }
        s.freqs = list("/sys/devices/system/cpu/cpufreq").iter().filter_map(|p| Kept::open(p.join("scaling_cur_freq"))).collect();
        s.batteries = list("/sys/class/power_supply")
            .into_iter()
            // A mouse or a headset is a battery too, but not the computer's.
            .filter(|p| word(p.join("type")).as_deref() == Some("Battery") && word(p.join("scope")).as_deref() != Some("Device"))
            .collect();
        for card in list("/sys/class/drm") {
            // card0-HDMI-A-1 is a connector, not a card.
            if !name(&card).strip_prefix("card").is_some_and(|n| n.bytes().all(|b| b.is_ascii_digit())) {
                continue;
            }
            let dev = card.join("device");
            if word(dev.join("vendor")).as_deref() == Some("0x10de") {
                s.nvidia.push(dev);
            } else if number(dev.join("gpu_busy_percent")).is_some() {
                s.amd.extend(Kept::open(dev.join("gpu_busy_percent")).map(|busy| Amd {
                    busy,
                    used: Kept::open(dev.join("mem_info_vram_used")),
                    total: Kept::open(dev.join("mem_info_vram_total")),
                    temp: list(dev.join("hwmon")).first().and_then(|h| Kept::open(h.join("temp1_input"))),
                }));
            }
        }
        // Real network cards only: a VPN's or a container's traffic also crosses one of them.
        for nic in list("/sys/class/net").iter().filter(|n| n.join("device").exists()) {
            s.received.extend(Kept::open(nic.join("statistics/rx_bytes")));
            s.sent.extend(Kept::open(nic.join("statistics/tx_bytes")));
        }
        s.disks = list("/sys/block").iter().filter(|d| d.join("device").exists()).map(|d| name(d).to_string()).collect();
        s
    }
}

/// The hottest of some temperatures, in degrees; nonsense readings are left out.
pub fn hottest<'a>(files: impl IntoIterator<Item = &'a Kept>) -> Option<f64> {
    files.into_iter().filter_map(Kept::number).map(|v| v / 1000.0).filter(|v| *v > 0.0 && *v < 150.0).reduce(f64::max)
}
