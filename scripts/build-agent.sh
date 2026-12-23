#!/bin/sh
# Builds the unchanged OpenLogi agent from this fork for both Mac
# architectures and places it as the executable of the MXBar Agent helper.
# Xcode runs this as the "Build agent" phase of the MXBar Agent target; Xcode
# then signs the helper. Run by hand, it only leaves the universal binary in
# target/mxbar-agent/.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
"$ROOT/scripts/check-toolchain.sh"

# Xcode runs build phases with a minimal PATH and its own SDK settings.
export PATH="$HOME/.cargo/bin:$PATH"
unset SDKROOT
SDKROOT=$(xcrun --sdk macosx --show-sdk-path)
export SDKROOT
export MACOSX_DEPLOYMENT_TARGET=27.0

TARGETS="aarch64-apple-darwin x86_64-apple-darwin"
BIN=openlogi-agent
OUT="$ROOT/target/mxbar-agent"

# Built exactly as upstream's packaging builds it (xtask bundle/embed.rs).
for target in $TARGETS; do
    cargo build --locked --release -p openlogi-agent --bin "$BIN" --target "$target"
done

mkdir -p "$OUT"
lipo -create $(for t in $TARGETS; do echo "target/$t/release/$BIN"; done) -output "$OUT/$BIN"

# Inside Xcode: put it where the helper's Info.plist says its executable is.
if [ -n "${TARGET_BUILD_DIR:-}" ] && [ -n "${EXECUTABLE_PATH:-}" ]; then
    DEST="$TARGET_BUILD_DIR/$EXECUTABLE_PATH"
    mkdir -p "$(dirname "$DEST")"
    # Copied on every build, which voids the helper's signature. (Comparing
    # first can't skip it: the copy in the helper is signed, the fresh
    # binary isn't.) The phase declares it as its output, so Xcode signs the
    # helper again afterwards.
    cp "$OUT/$BIN" "$DEST"
    echo "mxbar-agent: $DEST"
fi
