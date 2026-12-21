#!/bin/sh
# Packages the MXBar installed in /Applications as target/MXBar.dmg, for
# putting it back after a wipe. It holds the app and its agent, not your
# settings.
#
# Run from Terminal: scripts/make-dmg.sh
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
APP=/Applications/MXBar.app
DMG="$ROOT/target/MXBar.dmg"

if [ ! -d "$APP" ]; then
    echo "MXBar isn't in Applications. Run scripts/install.sh first."
    exit 1
fi
codesign --verify --deep --strict "$APP"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/MXBar.app"
ln -s /Applications "$STAGE/Applications"

mkdir -p "$ROOT/target"
hdiutil create -quiet -volname MXBar -srcfolder "$STAGE" -format UDZO -ov "$DMG"
hdiutil verify -quiet "$DMG"
echo "Made $DMG"
echo "Copy it somewhere that survives the wipe."
