# Phase 3: pointer settings for both mice

Saved to `docs/plans/phase-3.md` before any code. The agent already reads and writes every setting below, so no upstream changes are needed.

## Bridge (Rust, `crates/mxbar-bridge/src/pointer.rs`)
- One `pointer_panel(device)` call returns what the mouse offers (from its capabilities) and what it's set to now, read from the mouse through the agent.
- How each setting is written depends on where it lives:
  - **On the mouse** (DPI, pointer speed, report rate, SmartShift mode, threshold and force, haptic press force): written through the agent, read back, and only saved to config once the mouse confirms it, so the agent re-applies it after the mouse sleeps or reconnects. This copies how upstream's own app does it.
  - **In config** (scroll direction, wheel resolution, smooth scrolling, hold Back/Forward for horizontal scroll): saved, then the agent is told to reload.
- An error says which setting failed. If the mouse kept a different value (for example, rounded the DPI), the page shows that value.
- Tests with fake agent answers: a confirmed write, a refused write, a write the mouse changed, and a mouse that's asleep.

## App (SwiftUI, Impeccable)
- A "Pointer & Scrolling" section on each mouse's page, laid out like the camera page.
  - **Pointer:** DPI slider with your presets, pointer speed, report rate if offered.
  - **Scrolling:** SmartShift mode, threshold and force (force only on the MX Master 4), scroll direction, wheel resolution, smooth scrolling.
  - **MX Master 4 only:** haptic panel press force, with Reset to default.
  - **MX Anywhere 3S only:** "Hold Back for horizontal scroll" and "Hold Forward…" toggles. A press without scrolling still does Back or Forward.
- A slider sends only the latest value while you drag, then the final value when you let go, the same as the camera sliders.
- A mouse that's asleep or disconnected shows its last known values greyed out. They refresh when it wakes.

## Testing
- UI against the mock agent first, then on the real MX Master 4.
- Done when every setting round-trips: write, the agent confirms, and the page shows the value read back.
- The MX Anywhere 3S needs Bluetooth testing, which is still pending from Phase 1. If it isn't to hand, its section is checked against the mock and noted as not tested on hardware.

## Commits
1. `docs: plan Phase 3`
2. `feat(bridge): add the pointer settings service`
3. `feat(app): add pointer and scrolling settings`

Then code-simplifier, the broader checks, and the review checkpoint.

## Decisions (21 Dec 2026, approved with "Start the plan")
- DPI presets are kept as quick buttons beside the slider, read from and saved to the device's config presets.
- The MX Anywhere 3S is checked against the mock unless it's available; hardware testing is noted as pending if not.

## Status (21 Dec 2026): done, awaiting review

Verified on the MX Master 4 by the user: DPI and presets, haptic press force (the device's range is narrow, so the change is slight), wheel mode, SmartShift and its threshold and force, scroll direction, high-resolution and smooth scrolling. Every write is read back from the mouse.

MX Anywhere 3S, against the mock agent with its recorded fixture: the panel reads DPI, SmartShift (with ratchet force) and wheel settings, and a DPI write reads back. The fixture predates upstream's `virtual_thumbwheel` capability, so the hold Back/Forward toggles stay hidden there; the setting saves, but showing and using it needs the real mouse.

Checks at phase end: `cargo fmt --check`, `cargo clippy -D warnings` and `cargo test` (43 tests) on `mxbar-bridge`; Xcode Debug and Release builds with no Swift warnings. The only upstream change remains the workspace `members` line.

Deviations from the plan:
- Sliders write when released rather than streaming values while dragging: each write goes to the mouse, is saved and read back.
- The planned fake-agent tests became tests of the panel and write rules (what is shown, what is written, what is offered); the IPC round trips were checked against the real agent and the mock instead.

Not yet tested: the asleep/wake behaviour, and the MX Anywhere 3S on Bluetooth (including hold Back/Forward + wheel).
