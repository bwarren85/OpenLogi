# Phase 4: button remapping and per-app profiles

Saved to `docs/plans/phase-4.md` before any code. The agent already runs remaps and switches per-app profiles; MXBar adds the screens and writes config through openlogi-core and `reload_saved_config_with_verdict`. No upstream changes.

## 1. Before building
- **Your current Options+ mapping:** at the desk, screenshot each mouse's button assignments in Options+ (global and any per-app ones), including the haptic panel's gestures. That's the "done when" target, and it decides whether the haptic panel gets Previous/Next Desktop gestures as well as Mission Control.
- **Mouse drawings:** trace your MX Master 4 photos (top and side) into SwiftUI line drawings, previewed for your OK first. Needs top and left-side photos of the MX Anywhere 3S too.

## 2. Bridge
- Read each mouse's buttons and their actions (tap, hold, gesture directions) from the config, plus the action catalog, filtered: no Actions Ring.
- Write one button's action, globally or for one app, and add or remove an app profile. Unit tests for each, including that `ShowActionsRing` is never written and the haptic panel defaults to Mission Control.

## 3. Mouse pages
- The camera page's layout: the drawing on a pinned left side with a callout per button showing its action ("Gesture button: Mission Control"); settings cards scroll on the right.
- MX Master 4: left, right, middle, back, forward, thumb wheel, gesture button, haptic panel, button behind the wheel. MX Anywhere 3S: left, right, middle, back, forward, button behind the wheel.
- Click a callout (or the button on the drawing) to open the action inspector.

## 4. Action inspector
- Tap action, and a separate hold action where the button supports it; gesture directions (up, down, left, right, click) for the gesture button and haptic panel.
- Searchable catalog grouped as upstream groups it, plus "Custom shortcut…" that records keys.
- Reset to MXBar's default.

## 5. Per-app profiles
- An app picker above the drawing: "All apps" plus each app with its own profile. Add one from running or installed apps; remove it.
- Buttons an app overrides are marked; the rest show the global action.
- Test: switching apps switches the actions, with the real agent.

## 6. Menu bar and finish
- The panel already has both mice's batteries, camera profiles and the preview. (Auto-framing, and its toggle, was later dropped; see PLAN.md.)
- Mock agent with the two recorded mouse profiles for UI work; your hardware checks for the real mapping. Impeccable review, code-simplifier, builds, checkpoint.

## Commits
One per step: `docs: plan Phase 4`, `feat(bridge): read button bindings`, `feat(app): add the MX Master 4 drawing`, and so on.

## Changes during the build

- **Renders, not drawings.** The traced line drawings were rejected. MXBar instead fetches Logitech's renders and button hotspots at runtime from upstream's public asset mirrors (`openlogi-assets`), as OpenLogi's own app does, into `~/Library/Caches/<bundle id>/device-art`. Nothing is committed, so the repo stays public and code-only. Mice get the render for the colour they report; the MX Brio doesn't report one, so it uses the graphite default.
- **Button positions** come from Logitech's metadata for the side render.
- **Left and right click aren't remappable.** They always click, so they aren't offered at all, in the app or the bridge.
- **Home page instead of a sidebar.** The window opens on a card per device with its render and state; clicking one opens its page, the back button or ⌘0 returns. ⌘1–3 and the menu bar still open a page directly. Page headers show the render in place of the symbol tile.
- **App picker** adds an app with an Open panel in /Applications rather than a list of running apps.
- **Scroll speed and thumb wheel speed** were added to the Scrolling card at the user's request: the agent's `vertical_scroll_sensitivity` (app-wide, so it applies to both mice) and the MX Master 4's own `thumbwheel_sensitivity`, on 0–100 sliders with 1× in the middle (the thumb wheel's scale was later recalibrated, see below). Options+ turned out to have no acceleration setting (its scroll panel is speed, direction, force, smooth scrolling and SmartShift), so none was added.
- **MX Anywhere 3S hidden.** It's only needed on a work MacBook in 2027, so the app leaves it out of the home page, the menu bar and the ⌘ shortcuts (`DeviceID.shown`). The bridge and the app keep all its support; adding `.anywhere` back to that list restores it.
- **Options+ defaults.** From the Options+ screenshots, three controls default to Options+'s factory setup instead of upstream's: the gesture button does "Window navigation" (hold + left/right switches desktops, up opens Mission Control, down App Exposé, a click Mission Control), the button behind the wheel switches the wheel mode (upstream's is Cycle DPI Presets), and the haptic panel stays Mission Control. The agent uses upstream's default for any button with nothing stored, so MXBar writes these on its first read, only for buttons that have nothing stored yet. Reset returns to them.
- **Back and Forward default to Browser Back and Browser Forward.** Upstream's default sends a plain button 4/5 click, which Finder and Safari ignore (Options+ had the same problem until the action was picked by hand). Browser Back and Forward press the app's own Back and Forward menu items (⌘[ and ⌘]), so they're written once like the other defaults. Apps where ⌘[ means something else can get Back (Button 4) in an app profile.
- **Thumb wheel Reverse direction.** Options+ can invert the thumb wheel and the agent can't, so the thumb wheel's popover has a Reverse direction switch that swaps its Turn up and Turn down actions (Scroll Left and Scroll Right) in the profile shown. Nothing is sent to the mouse; the agent just runs the other action. Testing on the mouse showed the agent's sideways scroll comes out the other way from the mouse's own whenever the agent handles the wheel (any speed but 1×, or any changed action), and slower. `mxbar-bridge/src/thumb_wheel.rs` owns the fix: it stores sideways scrolls mirrored whenever the agent has the wheel and reads them back mirrored, and for Reverse at 1× it stores the speed one step above 1× (shown as 1×) so the agent keeps the wheel. The agent's speed was calibrated by feel: its top speed matches the mouse's own scrolling, so the Thumb wheel speed slider runs from 0.1× to 1.0× of native with 1.0× at the right end, stored as the agent's maximum whenever it has the wheel (which also keeps a reversed wheel at 1× with the agent, replacing the one-step nudge).
- **The build linked the previous build's bridge.** Xcode copies the library out of the XCFramework before the phase that rebuilds it runs, so a single build ran the last build's Rust code (and a bridge API change failed its first build). `scripts/build-bridge.sh` now refreshes Xcode's copy of the library; a bridge API change still needs a second build for its headers.

## Results

Signed off on 21 Dec 2026 after the user checked on the MX Master 4: gestures, the button behind the wheel, the haptic panel, remapping, an app profile, a custom shortcut, the scroll speed slider, thumb wheel Reverse and speed, and Back and Forward in Finder and Safari.

Checks at phase end: `cargo fmt --check`, `cargo clippy -D warnings` and `cargo test` (76 tests) on `mxbar-bridge`; Xcode Debug and Release builds succeed. The Release build shows four Swift warnings, all in camera code from Phases 2–3b (`CameraActivity.swift`, `CameraModel.swift`, `CameraPreview.swift`), none from Phase 4. The only upstream change remains the workspace `members` line.

Left for later: per-app scroll settings for games (the agent only varies button bindings per app).
