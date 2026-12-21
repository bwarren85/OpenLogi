# MXBar: Phase 0 + Phase 1 plan

## Phase 0: setup (mostly done already)
- Done: fork at github.com/bwarren85/OpenLogi, `upstream` remote, PLAN.md + CLAUDE.md committed and pushed (96acff05). Upstream's .gitignore lists `/PLAN.md`, so I force-added it and left .gitignore alone.
- Already on this Mac: Xcode 27.3, rustup, OpenLogi.app, Logi Options+.
- To do: `rustup show` in the repo to install the toolchain, then `cargo check -p openlogi-ipc -p openlogi-camera` as a baseline.
- Note: rust-toolchain.toml is `channel = "stable"`. Only Cargo.toml's rust-version pins 1.99. I'll fix the wording in CLAUDE.md and won't edit the toolchain file.
- Check yourself: OpenLogi still has its Input Monitoring and Accessibility grants (System Settings → Privacy & Security).
- First step after approval: copy this plan to docs/plans/phase-1.md (`docs:` commit), before writing any code.

## Phase 1: bridge
- New crate `crates/mxbar-bridge`: `crate-type = ["staticlib", "lib"]`, with UniFFI proc-macros (I'll check the current version on Context7). Add it to the root `members`; that's the only upstream edit.
- Dependencies: openlogi-ipc, openlogi-core, openlogi-camera, tokio, uniffi.
- `Bridge` object owns a tokio runtime. `start(listener)` connects with `connect_as(ClientKind::Gui)`, then loops on `Observer::state`. It reconnects with backoff on failure.
- Callback trait `BridgeListener`: `on_connection(state)` and `on_devices(list)`.
- ConnectionState values: Connecting, Connected, AgentMissing, VersionSkew{agent}, Error(msg).
- Device records: id, name, kind (mouse or camera), transport (Bolt, Bluetooth or USB), online, battery percent/level/charging.
- Mapped from the observe snapshot's inventory, filtered to MX Master 4 and MX Anywhere 3S by model ID. Mice not yet seen show as offline.
- Brio presence: poll `openlogi_camera::enumerate_cameras()` every 2 s, filter on the Brio's product ID, and emit only on change.
- Socket: the agent reads `OPENLOGI_PROFILE`. The Debug scheme sets `dev` (mock agent), Release leaves it unset (installed agent).
- Tests: snapshot→device mapping and the scope filter from fixture data, plus one test that connects to the mock agent.

## Phase 1: build pipeline
- `scripts/build-bridge.sh`: build for both Mac architectures, lipo them together, run uniffi-bindgen to produce Swift and the modulemap, then xcodebuild -create-xcframework into `app/Frameworks/`.
- The Xcode project runs it as a pre-build phase, so one Xcode build covers everything.

## Phase 1: app
- `app/MXBar.xcodeproj`: SwiftUI, macOS 26, Personal Team signing, bundle ID `com.bwarren85.mxbar` (rename now if you want).
- An `@Observable` `AgentModel` adapts the callbacks onto the main actor.
- `MenuBarExtra`: connection status, the two mouse batteries, Brio present/absent, Open MXBar, Quit.
- Main window: `NavigationSplitView` with a sidebar of the three devices. Detail view shows status, transport and battery only for now.
- Impeccable for the UI pass, code-simplifier before review.

## Verification (Done-when)
- Mock agent in a visible Terminal window: devices show up and battery changes live.
- Real agent with the OpenLogi GUI quit: both mice's battery and the Brio's presence update live. Unplugging the Brio, a KVM switch and the mouse sleeping all update the UI.
- Commits: one per step (bridge crate, build script, Xcode skeleton, UI pass). Phase-end checks, then a review checkpoint.

## Open questions
- Is bundle ID `com.bwarren85.mxbar` and the MXBar name final?

## Status at the review checkpoint (21 Dec 2026)

### Done
- Phase 0: fork, remotes, toolchain, baseline `cargo check`; CLAUDE.md toolchain note corrected.
- Bridge (`crates/mxbar-bridge`, UniFFI 0.33): `Bridge.start/stop`, `BridgeListener` with `onConnection`, `onMice`, `onBrio`. Reconnects with backoff (250 ms → 10 s). 8 unit tests (mapping, scope filter, duplicates, offline wpid match, connection-state mapping).
- `scripts/build-bridge.sh`: arm64 + x86_64 lipo, `uniffi-bindgen-swift` headers/modulemap/Swift, XCFramework into `app/Frameworks/` (gitignored). Runs as the Xcode pre-build phase.
- `app/MXBar.xcodeproj`: synchronized `MXBar/` folder, Swift 6, macOS 26, bundle ID `com.bwarren85.mxbar`, no sandbox (needs the agent socket and IOKit).
- Menu bar menu and main window with the three-device sidebar; Impeccable polish pass (offline dimming, recovery copy, tabular digits).
- `scripts/run-mock-agent.sh`: mock agent with both mice, merged from upstream's fixtures.

### Verified against the mock agent
Both mice appear with transport and battery. Console `battery`/`offline`/`online` changes show live. `disconnect` reconnects on its own. Stopping the agent shows the banner and clears the stale mouse state; starting it again reconnects. The real MX Brio showed as connected through `openlogi-camera`.

### Deviations from the plan
- Brio is matched by name (`brio` in the camera name), not product ID. Upstream has no MX Brio PID constant, and the camera list is already filtered to Logitech.
- Agent socket chosen by scheme, not configuration: **MXBar** (installed agent) and **MXBar (mock agent)** (`OPENLOGI_PROFILE=dev`).
- No automated mock-agent test. The mock is a binary, not a library, so the smoke test is manual with `scripts/run-mock-agent.sh`.
- Swift needs `SWIFT_INCLUDE_PATHS = $(BUILT_PRODUCTS_DIR)/include` and a plain (not `framework`) modulemap to import the static-library XCFramework.

### After review (21 Dec 2026)
- Installed upstream OpenLogi v0.9.1-beta.144 (protocol 46; same notarized Developer ID, so TCC grants carry over). The old 0.9.0 app is kept in the session scratchpad.
- The real mouse reports the codename "MX Master 4 for Mac" (wpid 0xb042, extended model 4); the bridge now accepts it. `cargo run -p mxbar-bridge --example dump_inventory` prints what the agent reports.
- Xcode could link a stale bridge: the script phase raced the XCFramework copy. The bridge now builds in its own aggregate target (`MXBarBridge`) that the app depends on.
- Signing: Personal Team, "Development" certificate (not "Sign to Run Locally", which is ad-hoc).
- Real agent: MX Master 4 for Mac shows battery and Bolt live. The MX Anywhere 3S wasn't in the agent's inventory at the time.

### Blocked on you (original list)
1. **Protocol skew with the installed agent.** OpenLogi 0.9.0 (installed) speaks protocol 45; the fork tracks upstream master (v0.9.1-beta.144 + later), which speaks 46. MXBar correctly reports "agent is older". Options: (a) install upstream's v0.9.1-beta.144 release, which speaks 46 (recommended; nothing in the IPC crate changed since), or (b) pin the fork to v0.9.0 and give up 215 upstream commits.
2. **Signing.** Open `app/MXBar.xcodeproj` → MXBar target → Signing & Capabilities → Team: your Personal Team. CLI builds so far are unsigned.
3. **Hardware Done-when.** With the OpenLogi GUI quit: both mice's battery and Brio presence live, including a KVM switch, a Brio unplug and a mouse sleeping.
4. Confirm the bundle ID `com.bwarren85.mxbar` and the MXBar name.

## Sign-off (21 Dec 2026)
Signed off by the user. Verified on hardware: MX Master 4 for Mac battery live over Bolt, KVM switch, Brio unplug/replug. **Deferred:** MX Anywhere 3S over Bluetooth, and a mouse going to sleep. Retest both during Phase 2.

Note: quitting the OpenLogi app also stops its agent. To run the agent without the GUI, open `OpenLogi.app/Contents/Library/LoginItems/OpenLogi Agent.app` (Finder → Show Package Contents).
