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
- The panel already has both mice's batteries, camera profiles and the preview. The auto-framing toggle comes with Phase 6.
- Mock agent with the two recorded mouse profiles for UI work; your hardware checks for the real mapping. Impeccable review, code-simplifier, builds, checkpoint.

## Commits
One per step: `docs: plan Phase 4`, `feat(bridge): read button bindings`, `feat(app): add the MX Master 4 drawing`, and so on.
