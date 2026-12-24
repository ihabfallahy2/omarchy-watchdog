//! Reading /proc and /sys.

use std::fs::File;
use std::os::unix::fs::FileExt;
use std::path::{Path, PathBuf};

/// A file that is read again and again, kept open.
pub struct Kept(File);

impl Kept {
    pub fn open(path: impl AsRef<Path>) -> Option<Kept> {
        File::open(path).ok().map(Kept)
    }
    /// Its whole content, in a buffer the caller reuses.
    pub fn read<'a>(&self, buf: &'a mut Vec<u8>) -> &'a str {
        buf.clear();
        loop {
            let at = buf.len();
            buf.resize(at + 4096, 0);
            let n = self.0.read_at(&mut buf[at..], at as u64).unwrap_or(0);
            buf.truncate(at + n);
            if n == 0 {
                break;
            }
        }
        std::str::from_utf8(buf).unwrap_or("")
    }
    pub fn number(&self) -> Option<f64> {
        let mut b = [0; 64];
        let n = self.0.read_at(&mut b, 0).ok()?;
        first_number(std::str::from_utf8(&b[..n]).ok()?)
    }
}

pub fn first_number(text: &str) -> Option<f64> {
    text.split_whitespace().next()?.parse().ok()
}
pub fn word(path: impl AsRef<Path>) -> Option<String> {
    std::fs::read_to_string(path).ok().map(|s| s.trim().to_string())
}
pub fn number(path: impl AsRef<Path>) -> Option<f64> {
    first_number(&std::fs::read_to_string(path).ok()?)
}
/// What is in a folder, in a steady order.
pub fn list(dir: impl AsRef<Path>) -> Vec<PathBuf> {
    let mut all: Vec<PathBuf> = std::fs::read_dir(dir).into_iter().flatten().flatten().map(|e| e.path()).collect();
    all.sort();
    all
}
pub fn name(path: &Path) -> &str {
    path.file_name().and_then(|n| n.to_str()).unwrap_or("")
}
