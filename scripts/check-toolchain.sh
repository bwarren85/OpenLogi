#!/bin/sh
# Checks that Rust can build both Mac architectures, and says what to do when
# it can't. Silent when it can.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# The toolchain in effect, and so its targets, depends on the folder.
cd "$ROOT"
export PATH="$HOME/.cargo/bin:$PATH"

if ! command -v cargo >/dev/null 2>&1 || ! command -v rustup >/dev/null 2>&1; then
    echo "Rust isn't installed. Install it from https://rustup.rs, then run this again."
    exit 1
fi

installed=$(rustup target list --installed)
missing=
for target in aarch64-apple-darwin x86_64-apple-darwin; do
    echo "$installed" | grep -qx "$target" || missing="$missing $target"
done

if [ -n "$missing" ]; then
    echo "Rust is missing a build target. In Terminal, run: rustup target add$missing"
    exit 1
fi
