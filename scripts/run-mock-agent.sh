#!/bin/sh
# Runs upstream's mock agent on the dev socket with MXBar's two mice
# (MX Master 4 on Bolt, MX Anywhere 3S on Bluetooth), merged from upstream's
# device fixtures. Run it in a Terminal window and type console commands
# (`devices`, `battery 1 15 charging`, `offline 2`, `disconnect`, `help`).
# Then run the "MXBar (mock agent)" scheme in Xcode.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
export PATH="$HOME/.cargo/bin:$PATH"

PROFILE="$ROOT/target/mxbar-mock/two-mice.json"
mkdir -p "$(dirname "$PROFILE")"

# The fixtures are anonymised with the same unit ID; the mock rejects
# duplicates, so the Anywhere 3S gets its own.
python3 -I - fixtures/devices/mx-master-4-001/profile.json \
    fixtures/devices/mx-anywhere-3s-001/profile.json "$PROFILE" <<'PY'
import json, sys
master, anywhere, out = sys.argv[1:4]
profile = json.load(open(master))
extra = json.load(open(anywhere))
for inventory in extra["inventories"]:
    for device in inventory["paired"]:
        device["model_info"]["unit_id"] = [0x4D, 0x58, 0x42, 0x02]
profile["id"] = "mxbar-two-mice"
profile["name"] = "MXBar: MX Master 4 + MX Anywhere 3S"
profile["inventories"] += extra["inventories"]
profile["settings"] += extra["settings"]
json.dump(profile, open(out, "w"), indent=1)
PY

exec cargo run -p openlogi-agent --bin openlogi-agent-mock -- --fixture "$PROFILE"
