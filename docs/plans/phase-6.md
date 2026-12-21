# Phase 6 plan: per-app scrolling, app tests and the last checks

Agreed on 22 Dec 2026. One commit per step, no upstream crate changes.

## How per-app scrolling works
- On the mouse page, pick or add an app in the existing app bar. A "Scrolling in <app>" card offers scroll speed, smooth scrolling and wheel mode.
- Each setting starts as "Same as All Apps", so you only change what you want.
- MXBar switches the settings when that app comes to the front, and puts your normal ones back when you leave it.
- Wheel mode offers Ratchet (never free-spins), SmartShift and Free spin.

## Limits
- MXBar has to be running. If it quits normally, it restores your settings first.
- The agent keeps one scroll speed for all mice, so a game's speed applies to both while it's in front.
- An app without a bundle identifier (some Steam or Windows games) can't be added, as with button profiles today.

## Build steps, one commit each
1. Save this plan as `docs/plans/phase-6.md`.
2. **Bridge:** apply an app's scroll settings and restore the normal ones. Speed and smoothing go through the config; wheel mode goes to the mouse without being saved.
3. **Test target:** add `MXBarTests` to the Xcode project, running without opening MXBar. Cover formatting, shortcuts and the device list.
4. **Switching:** watch the front app, wait about 0.3 s so quick Cmd-Tabs don't cause writes, and only write what differs. Test-driven in the new target.
5. **Recovery:** store your normal settings before each switch, so a crash mid-game is put right at the next launch. Reapply the wheel mode if the mouse sleeps or the KVM switches mid-game.
6. **Card:** add it to the mouse page in the existing style, and mark apps that have scroll settings.
7. **Phase end:** code-simplifier, bridge and app tests, Debug and Release builds, no upstream crate changes.

## Checks with the user, after `scripts/install.sh`
- In a game: speed, smoothing and wheel mode change, then return when you leave. Repeat after a KVM switch.
- Let the mouse sleep, then wake it: MXBar shows it asleep, then the right settings.
- Share your screen in a real video call: the floating preview stays hidden from the other person.

After sign-off, push everything to the public fork.

## Results

Signed off on 22 Dec 2026. The user checked the installed build and all four checks passed: scroll settings in a game (including after a KVM switch), mouse sleep and wake, and the floating preview staying hidden in a video call.

Checks at phase end: `cargo fmt --check`, `cargo clippy -D warnings` and `cargo test` (86 tests) on `mxbar-bridge`; `scripts/test-app.sh` (23 tests); Debug and Release builds with no Swift warnings and valid signatures. The only upstream change remains the workspace `members` line.

How it works:
- `AppScrollModel` follows the app in front and saves the normal settings (`AppScrollNormal` in MXBar's defaults) until they're back in effect, which is what restores them after a crash. Profiles are in `AppScrollProfiles`. A build using the mock agent keeps its own copy.
- `mxbar-bridge/src/app_scroll.rs` writes speed and smoothing to the config, and the wheel mode to the mouse without saving it.
- The wheel mode is only taken over for an app that sets one, so the button behind the wheel keeps working elsewhere.
- Only the MX Master 4 has the card: the agent keeps one scroll speed for all mice.

Found and fixed during the phase:
- A normal setting changed while the mouse slept, after leaving a game, was overwritten when it woke.
- Messages still named the OpenLogi agent and app; they now say MXBar Agent.
