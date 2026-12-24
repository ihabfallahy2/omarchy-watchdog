//! Closes, pauses and resumes processes.
//!
//! An id can be reused between a list being drawn and a button being pressed. Each one comes
//! with the start time it was seen with, and is signalled through a pidfd only if it still is
//! that very process, belongs to this user and is safe to touch.

use crate::procs::{parse_stat, protected};
use rustix::process::{Pid, PidfdFlags, Signal, getppid, getuid, pidfd_open, pidfd_send_signal};
use std::os::unix::fs::MetadataExt;

fn send(signal: Signal, target: &str) -> Option<()> {
    let (pid, start) = target.split_once(':')?;
    let (pid, start): (i32, u64) = (pid.parse().ok()?, start.parse().ok()?);
    if pid <= 1 {
        return None;
    }
    let id = Pid::from_raw(pid).filter(|p| Some(*p) != getppid())?;
    let fd = pidfd_open(id, PidfdFlags::empty()).ok()?;
    if std::fs::metadata(format!("/proc/{pid}")).ok()?.uid() != getuid().as_raw() {
        return None;
    }
    let line = String::from_utf8_lossy(&std::fs::read(format!("/proc/{pid}/stat")).ok()?).into_owned();
    let stat = parse_stat(&line).filter(|s| s.start == start && !protected(s.comm))?;
    pidfd_send_signal(&fd, signal).ok()?;
    if signal == Signal::TERM && stat.state == b'T' {
        let _ = pidfd_send_signal(&fd, Signal::CONT); // paused, it would not hear it
    }
    Some(())
}

/// Whether any of them was reached.
pub fn run(action: &str, targets: &[String]) -> bool {
    let signal = match action {
        "term" => Signal::TERM,
        "kill" => Signal::KILL,
        "stop" => Signal::STOP,
        "cont" => Signal::CONT,
        _ => return false,
    };
    targets.iter().filter(|t| send(signal, t).is_some()).count() > 0
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::process::ExitStatusExt;

    #[test]
    fn only_touches_the_process_it_was_shown() {
        let mut child = std::process::Command::new("sleep").arg("60").spawn().unwrap();
        std::thread::sleep(std::time::Duration::from_millis(100));
        let stat = || std::fs::read_to_string(format!("/proc/{}/stat", child.id())).unwrap();
        let (line, id) = (stat(), child.id());
        let start = parse_stat(&line).unwrap().start;
        let ask = |action: &str, start: u64| run(action, &[format!("{id}:{start}")]);
        assert!(!ask("kill", start + 1), "another process with the same id");
        assert!(ask("stop", start));
        std::thread::sleep(std::time::Duration::from_millis(100));
        assert_eq!(parse_stat(&stat()).unwrap().state, b'T');
        assert!(ask("term", start), "paused, and still closes");
        assert_eq!(child.wait().unwrap().signal(), Some(15));
    }
    #[test]
    fn refuses_nonsense() {
        for t in ["1:1", "-1:0", "0:0", "x:y", "12", ":", "99999999999:1"] {
            assert!(!run("kill", &[t.into()]), "{t}");
        }
        assert!(!run("dance", &["5:5".into()]));
    }
}
