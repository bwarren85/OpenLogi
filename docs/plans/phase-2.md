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

## 2b and 2c (approved 21 Dec 2026)

### 2b: bridge (Rust)
- **Camera service** in the bridge, wrapping `openlogi-camera`: read ranges and the current state, set a control, set an auto toggle, and apply a whole profile in one batch (`apply_settings`). Runs on a blocking thread and is exposed to Swift through UniFFI.
- **FOV** through the bridge's own `uvc::Brio`: writes only unit 10 selector 5 (0/1/2 = 90°/78°/65°) and reads it back. That one known-safe control may be written while another app is using the camera, since it's a control, not the format. `brio-xu` keeps refusing to probe while the camera is in use.
- **HDR off:** write backlight compensation = 0 on every apply. No HDR toggle anywhere.
- **Config writes:** load the config with `openlogi-core`, edit it with its camera helpers (`set_camera_controls`, `save_camera_profile`, `set_camera_active_profile`, `set_camera_stream_mode`), save it, then `reload_saved_config_with_verdict` over IPC, the same path upstream's GUI uses. Phase 3 will reuse this path.
- **Storing FOV:** an extra `fov` key in the per-camera `CameraControls` map. First, test that upstream ignores unknown keys when loading. If it doesn't, stop and ask.
- **Built-in profiles:** Default / Streaming / Video call, copied from upstream's GUI values (they're relative to each control's range) with a credit. Plus saved custom profiles through `openlogi-core`.
- **Re-apply on reconnect:** `watch_brio` already polls every 2 s. When the Brio reappears (KVM switch, replug, wake), apply the active profile, FOV and HDR off, then tell Swift. Debounced, and retried once if the camera isn't ready yet.
- **USB link speed:** pass upstream's slow-link check (`usb_link`) through to Swift for the warning.
- Tests: reconnect-transition logic as a sans-I/O state type, profile maths, the config round-trip, and unknown keys ignored.

### 2b: app (SwiftUI, Impeccable)
- Brio detail page: large preview on top, then a profile picker (built-ins plus custom; save, rename, delete), then groups **Framing** (FOV preset segmented control, zoom, pan, tilt), **Exposure** (auto, exposure, gain, low-light, anti-flicker, backlight hidden because it's HDR), **Colour** (auto white balance, temperature, tint, brightness, contrast, saturation, sharpness) and **Focus** (auto, focus).
- Sliders write while dragging, rate-limited, and are saved when the drag ends. Controls the camera doesn't report are hidden.
- Preview: native AVFoundation (`AVCaptureSession` with a preview layer). Resolution and frame-rate picker from the device's formats, labelled "Preview only", saved as `camera_stream_mode`.
- If another app is using the camera, the preview opens without touching the active format, and the picker is disabled with a note saying why.
  - Changed after testing (21 Dec 2026): the user wants to raise the resolution other apps get, so a resolution picked in MXBar now applies even while another app uses the camera. Opening the preview still never changes it on its own. `isInUseByAnotherApplication` stays false while FaceTime streams, so the check uses CoreMediaIO's `kCMIODevicePropertyDeviceIsRunningSomewhere`.
- Camera permission: `NSCameraUsageDescription` plus the camera entitlement under the hardened runtime. Show a clear state, with a link to System Settings, when access is denied.
- Slow-USB-link warning shown under the picker, as upstream does.

### 2c: floating preview panel
- `NSPanel` (non-activating, floating level) hosting a SwiftUI preview. Opened and closed from the menu bar and the main window, and closed only by the user.
- Collection behaviour: on all desktops and over full-screen apps. Position and size remembered (frame autosave). Locked aspect ratio from the current format. Optional snapping to screen corners.
- `sharingType = .none` to keep it out of screen sharing. Test with QuickTime screen recording and a video call screen share on macOS 26, and record the result in the plan.
- Mirror and framing-grid toggles, preview only, remembered.
- Global shortcut through Carbon `RegisterEventHotKey` (no Accessibility prompt). Default ⌃⌥⌘P, changeable in the app's settings, so a mouse button can trigger it through the agent's custom-shortcut action.
- Shares one capture session with the detail-page preview, so the camera is opened once.

### Order, commits, checks
- One commit per step: camera service, config writes, FOV/HDR, reconnect re-apply, Swift panel, preview, panel, shortcut. Context7 for AVFoundation, AppKit and Carbon docs.
- Hardware checks: KVM switch re-applies the profile and FOV with HDR off; FaceTime running while the preview opens leaves its format alone; the panel stays on top across desktops and full screen; screen-share exclusion.
- Then code-simplifier, the broader checks, and the Phase 2 review checkpoint, with results written to `docs/plans/phase-2.md`.

### Decisions
- Preview shortcut default ⌃⌥⌘P; corner snapping is an option, off by default.

### Status (21 Dec 2026): 2b and 2c done, awaiting review

Verified on hardware by the user: FOV presets, live slider adjustment, built-in and saved profiles (save, rename, delete), profile re-applied after a KVM switch, live preview, floating panel (shortcut, resize, reopen in place, on top across desktops and over full-screen apps, hidden from screenshots, corner snapping), Settings shortcut recorder, and a picked resolution reaching FaceTime and staying after the camera page closes.

Checks at phase end: `cargo fmt --check`, `cargo clippy -D warnings` and `cargo test` (36 tests) on `mxbar-bridge`; Xcode Debug and Release builds with no Swift warnings. The only upstream change remains the workspace `members` line.

Deviations from the plan:
- The bridge landed as one commit for the camera service rather than one per step.
- After an FFI change, the first Xcode build can copy the previous generated header; a second build fixes it.
- The camera page uses two columns at 860 pt and wider; one column was too tall.
- A picked resolution now applies while another app uses the camera (see the 2b note above), and the picker is split into resolution (4K, 1440p, 1080p, 720p) and frame rate (24, 30, 60 fps).
- `isInUseByAnotherApplication` reads false while FaceTime streams, so in-use detection uses CoreMediaIO.
- Corner snapping works from the gaps to the screen edges and restores the size macOS tiling may set during a drag.

Not covered: screen sharing in a video call (only screenshots were checked); the Phase 1 MX Anywhere 3S and mouse-sleep checks are still deferred.
