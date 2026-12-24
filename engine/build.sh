#!/bin/bash
# Builds the programs in bin/. With the pinned toolchain the result is the same, byte for
# byte, on any computer: static, without a system linker and without local paths inside.
#   engine/build.sh [output folder]
set -euo pipefail
cd "$(dirname "$0")"
out=$(realpath -m "${1:-../bin}"); mkdir -p "$out"
cargo_home=${CARGO_HOME:-$HOME/.cargo}
export RUSTFLAGS="-C linker=rust-lld -C linker-flavor=ld.lld -C target-feature=+crt-static --remap-path-prefix=$cargo_home=/cargo --remap-path-prefix=$PWD=/engine"
for cpu in x86_64 aarch64; do
  cargo build --release --locked --target "$cpu-unknown-linux-musl"
  install -m 755 "${CARGO_TARGET_DIR:-target}/$cpu-unknown-linux-musl/release/watchdog" "$out/watchdog-$cpu"
done
