//! Watchdog's engine: reads the sensors, looks at the processes, signals them and
//! serves the dashboard. One small process, started by the shell plugin.
//!
//!   watchdog [plugin folder]             sample until stdin closes
//!   watchdog --once                      print one sample
//!   watchdog signal term|kill|stop|cont <pid>:<start time> ...
//!
//! Commands on stdin, one per line:
//!   fast      every second, with processes       (the panel is open)
//!   normal    every two seconds, with processes  (something may be wrong)
//!   slow      every five seconds, sensors only   (all calm)
//!   serve <language> <sensitivity> <figure>       (the dashboard; answers with its address)
#![forbid(unsafe_code)]

mod files;
mod signals;
mod nvidia;
mod procs;
mod sample;
mod sensors;
mod serve;

use std::io::{BufRead, Write};
use std::process::ExitCode;
use std::sync::mpsc::{RecvTimeoutError, SyncSender, TrySendError, channel};
use std::time::{Duration, Instant};

pub enum Msg {
    Command(String),
    Gone,
    Nvidia(Option<sample::Gpu>),
    /// A dashboard page wants the samples.
    Join(SyncSender<String>),
}

const SECOND: Duration = Duration::from_secs(1);
/// How long the dashboard's server waits for a page before it goes away.
const LINGER: Duration = Duration::from_secs(30);

fn say(line: &str) {
    let mut out = std::io::stdout().lock();
    // Nobody left to read it: the shell is gone.
    if writeln!(out, "{line}").and_then(|_| out.flush()).is_err() {
        std::process::exit(0);
    }
}

fn run(root: String) {
    let (tx, rx) = channel();
    let input = tx.clone();
    let reader = std::thread::Builder::new().stack_size(64 * 1024).spawn(move || {
        for line in std::io::stdin().lock().lines().map_while(Result::ok) {
            if input.send(Msg::Command(line)).is_err() {
                return;
            }
        }
        let _ = input.send(Msg::Gone);
    });
    if reader.is_err() {
        return;
    }
    // A sample does not need to be punctual: let the kernel wake us together with others.
    let _ = std::fs::write("/proc/self/timerslack_ns", "100000000");

    let mut watch = sample::Watch::new(tx.clone());
    let (mut pace, mut procs) = (2 * SECOND, true);
    let mut due = Instant::now() + SECOND / 2;
    let mut pages: Vec<SyncSender<String>> = Vec::new();
    let mut server: Option<serve::Server> = None;
    let mut lonely = Instant::now();
    loop {
        match rx.recv_timeout(due.saturating_duration_since(Instant::now())) {
            Ok(Msg::Gone) | Err(RecvTimeoutError::Disconnected) => return,
            Ok(Msg::Nvidia(answer)) => watch.nvidia.answer(answer),
            Ok(Msg::Join(page)) => {
                let _ = page.try_send(format!("event: history\ndata: {}\n\n", watch.history_json()));
                pages.push(page);
                due = due.min(Instant::now() + SECOND / 2);
            }
            Ok(Msg::Command(line)) => {
                let mut words = line.split_whitespace();
                let had = procs;
                match words.next() {
                    Some("fast") => (pace, procs) = (SECOND, true),
                    Some("normal") => (pace, procs) = (2 * SECOND, true),
                    Some("slow") => (pace, procs) = (5 * SECOND, false),
                    Some("serve") => {
                        let words: Vec<String> = words.map(String::from).collect();
                        if server.is_none() {
                            server = serve::Server::start(&root, tx.clone());
                        }
                        if let Some(s) = &server {
                            s.setup(&words);
                            lonely = Instant::now();
                            say(&format!("{{\"dashboard\":\"{}\"}}", s.url));
                        }
                    }
                    _ => {}
                }
                if procs && !had {
                    // Look once now, so the next sample can tell what each process is using.
                    watch.glance();
                }
                if procs {
                    due = due.min(Instant::now() + SECOND * 2 / 5);
                }
            }
            Err(RecvTimeoutError::Timeout) => {
                watch.nvidia_every = SECOND
                    * if !pages.is_empty() || pace == SECOND {
                        3
                    } else if procs {
                        10
                    } else {
                        30
                    };
                let json = watch.sample(procs || !pages.is_empty());
                say(&json);
                if !pages.is_empty() {
                    let event = format!("data: {json}\n\n");
                    pages.retain(|p| !matches!(p.try_send(event.clone()), Err(TrySendError::Disconnected(_))));
                    lonely = Instant::now();
                } else if lonely.elapsed() > LINGER {
                    server = None;
                }
                due = Instant::now() + if pages.is_empty() { pace } else { pace.min(2 * SECOND) };
            }
        }
    }
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("signal") if args.len() > 2 => return if signals::run(&args[1], &args[2..]) { ExitCode::SUCCESS } else { ExitCode::FAILURE },
        Some("--version") => say(concat!("watchdog ", env!("CARGO_PKG_VERSION"))),
        Some("--once") => {
            let mut watch = sample::Watch::new(channel().0);
            std::thread::sleep(SECOND);
            say(&watch.sample(true));
        }
        Some(a) if a.starts_with('-') || a == "signal" => return ExitCode::from(2),
        root => run(root.unwrap_or(".").to_string()),
    }
    ExitCode::SUCCESS
}
