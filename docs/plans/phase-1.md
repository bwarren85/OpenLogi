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
