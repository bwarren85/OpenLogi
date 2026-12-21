# Phase 2 plan

Phase 2a comes first; 2b (camera panel) and 2c (floating preview) are planned in detail once 2a's findings are in `docs/brio-xu.md`.

## Decision (21 Dec 2026)
`openlogi-camera` keeps its IOKit USB code private and has no extension-unit API. Upstream stays unchanged: the bridge carries its own copy of the IOKit plumbing, adapted from `openlogi-camera/src/uvc_macos/iokit.rs` (MIT/Apache-2.0), credited in the source.

## 2a: Brio vendor-control snapshot tool

### Tool (`brio-xu`, a binary in `crates/mxbar-bridge`)
- `uvc` module: find the Brio on USB (Logitech vendor ID, name contains "Brio") and open it. Plain open where possible, never exclusive while another app uses the camera; the tool refuses to run then.
- Descriptor parser: list the extension units (unit ID, GUID, control bitmap), unit-tested on recorded descriptor bytes.
- For each control: GET_INFO, GET_LEN, GET_CUR, and GET_MIN/MAX/DEF/RES where supported. Controls the camera rejects are recorded and skipped.
- `brio-xu list`, `brio-xu snapshot <name>` (JSON in `target/brio-xu/`, no serial numbers), `brio-xu diff <a> <b>`.
- `brio-xu set <unit> <selector> <hex>`, only when the camera isn't in use, to confirm a finding.

### Finding the commands (user-driven)
- Quit the OpenLogi agent, then open Logi Options+ (only one app can own the Bolt receiver).
- Per setting: snapshot → change one thing in Options+ → snapshot → diff; repeat 2–3 times. Targets: HDR on/off, FOV 65° / 78° / 90°.
- Confirm each finding with `brio-xu set`.
- HDR persistence: HDR off in Options+ → quit Options+ → KVM away and back → check the picture in Photo Booth.
- Write unit GUID, selector, length, values and the persistence result to `docs/brio-xu.md`.
- If values can't be read back: record it, fall back to zoom presets and a later Windows USB capture. Don't block the phase.

### Also
- Retest the deferred Phase 1 checks (MX Anywhere 3S over Bluetooth, mouse sleep).

### Done when
`docs/brio-xu.md` records the HDR and FOV commands (or why they can't be found) and the HDR persistence result.

### Status (21 Dec 2026): 2a done
- HDR is the standard backlight compensation control (PU selector 1); FOV is unit 10 selector 5 (0/1/2 = 90°/78°/65°). Both confirmed by writing them with Options+ untouched. The camera stores both; another host's Options+ changes them, so MXBar re-applies on every reconnect. Details in `docs/brio-xu.md`.
- Deviations: snapshots read values only from declared selectors and only GET_CUR on vendor units, because some vendor controls hang the firmware; `brio-xu` keeps a skip list and recovers with a USB port reset (IOUSBDeviceInterface187). The persistence check read the controls back instead of using Photo Booth.
- Logi Options+ uninstalled after the findings were written.
- Still deferred: the Phase 1 checks (MX Anywhere 3S over Bluetooth, mouse sleep).
