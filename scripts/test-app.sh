#!/bin/sh
# Runs the app's unit tests (MXBarTests). They run on their own: MXBar isn't
# opened, and nothing connects to the agent or the mice.
#
# Run from Terminal: scripts/test-app.sh
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
LOG="$ROOT/target/test-app.log"
mkdir -p "$ROOT/target"

run() {
    (cd "$ROOT/app" && xcodebuild -project MXBar.xcodeproj -scheme MXBarTests \
        -configuration Debug -derivedDataPath ../target/xcode test) > "$LOG" 2>&1
}

"$ROOT/scripts/check-toolchain.sh"
# As in install.sh, a fresh clone needs the bridge's outputs before Xcode can
# plan a build.
if [ ! -e "$ROOT/app/Frameworks/MXBarBridge.xcframework" ] ||
    [ ! -e "$ROOT/app/MXBar/Generated/mxbar_bridge.swift" ]; then
    "$ROOT/scripts/build-bridge.sh" >> "$LOG" 2>&1 || {
        tail -20 "$LOG"
        exit 1
    }
fi

# As in install.sh, a change to the bridge's API needs a second build.
if ! run; then
    if ! grep -q "uniffi_mxbar_bridge_" "$LOG" || ! run; then
        grep -E "error:|✘" "$LOG" | sort -u | head -40
        echo "The app tests failed (log: $LOG)."
        exit 1
    fi
fi
grep -E "Test run with" "$LOG" | tail -1
