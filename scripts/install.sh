#!/bin/sh
# Builds MXBar (Release) and installs it to /Applications, replacing any
# earlier copy, then opens it and waits for its agent to answer.
#
# Run from Terminal: scripts/install.sh
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
APP_ID=com.bwarren85.mxbar
AGENT_LABEL=com.bwarren85.mxbar.agent.service
DEST=/Applications/MXBar.app
BUILT="$ROOT/target/xcode/Build/Products/Release/MXBar.app"
SOCKET="$HOME/.config/openlogi/agent.sock"
LOG="$ROOT/target/install-build.log"

# The official OpenLogi runs the same agent on the same socket and would fight
# MXBar's for the mice. It has to go first.
for official in /Applications/OpenLogi.app "$HOME/Applications/OpenLogi.app"; do
    if [ -e "$official" ]; then
        echo "The official OpenLogi is still installed at $official."
        echo "Remove it first (quit it, turn it off in Login Items, move it to the Bin)."
        exit 1
    fi
done

build() {
    (cd "$ROOT/app" && xcodebuild -project MXBar.xcodeproj -scheme MXBar \
        -configuration Release -derivedDataPath ../target/xcode build) > "$LOG" 2>&1
}

mkdir -p "$ROOT/target"
echo "Building MXBar (log: $LOG)…"
"$ROOT/scripts/check-toolchain.sh"
# Xcode can't plan a build without the bridge's outputs, so a fresh clone has
# to make them first.
if [ ! -e "$ROOT/app/Frameworks/MXBarBridge.xcframework" ] ||
    [ ! -e "$ROOT/app/MXBar/Generated/mxbar_bridge.swift" ]; then
    "$ROOT/scripts/build-bridge.sh" >> "$LOG" 2>&1 || { tail -20 "$LOG"; exit 1; }
fi
if ! build; then
    # A change to the bridge's API needs a second build: the first links
    # against the previous build's headers.
    if grep -q "uniffi_mxbar_bridge_" "$LOG"; then
        echo "Building again for the bridge's new API…"
        build || { tail -20 "$LOG"; exit 1; }
    else
        tail -20 "$LOG"
        exit 1
    fi
fi

# Waits up to 5 seconds for no process to match the pgrep arguments given;
# fails if something still does.
wait_for_exit() {
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -q "$@" || return 0
        sleep 0.5
    done
    ! pgrep -q "$@"
}

if pgrep -xq MXBar; then
    echo "Quitting MXBar…"
    osascript -e "tell application id \"$APP_ID\" to quit" >/dev/null 2>&1 || true
    wait_for_exit -x MXBar || { echo "MXBar didn't quit. Quit it and run this again."; exit 1; }
fi

# Stop the agent, however it was started: after a permission grant it
# relaunches itself outside launchd, and launchd can't replace that copy.
AGENT_EXE="MXBar Agent.app/Contents/MacOS/openlogi-agent"
if pgrep -fq "$AGENT_EXE"; then
    echo "Stopping MXBar Agent…"
    pkill -f "$AGENT_EXE" || true
    if ! wait_for_exit -f "$AGENT_EXE"; then
        pkill -9 -f "$AGENT_EXE" || true
        wait_for_exit -f "$AGENT_EXE" || { echo "MXBar Agent didn't stop."; exit 1; }
    fi
fi

echo "Installing to ${DEST}…"
rm -rf "$DEST"
ditto "$BUILT" "$DEST"

# Leave no second copy with the installed app's bundle IDs: macOS can run the
# agent from it, and mixes up the two copies' menu bar icons.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for copy in "$BUILT/Contents/Library/LoginItems/MXBar Agent.app" "$BUILT" "$(dirname "$BUILT")/MXBar Agent.app"; do
    "$LSREGISTER" -u "$copy" >/dev/null 2>&1 || true
    rm -rf "$copy"
done

# Start the new agent. (Before the first launch it isn't registered yet; MXBar
# registers it when it opens, and that starts it.)
launchctl kickstart "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1 || true

open "$DEST"

# Whether something accepts connections on the socket. (macOS's nc can't
# test a Unix socket without sending data, so this asks Python.)
answers() {
    python3 -I -c 'import socket, sys
s = socket.socket(socket.AF_UNIX)
s.settimeout(2)
s.connect(sys.argv[1])' "$1" >/dev/null 2>&1
}

echo "Waiting for the agent…"
for _ in $(seq 1 30); do
    if [ -S "$SOCKET" ] && answers "$SOCKET"; then
        echo "MXBar is installed and its agent is running."
        echo "If a mouse doesn't appear, MXBar's window says which permission MXBar Agent still needs."
        exit 0
    fi
    sleep 1
done
echo "The agent hasn't answered after 30 seconds."
echo "If MXBar's menu bar panel asks, allow it in System Settings > General > Login Items."
exit 1
