# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

## Users

One person: the owner, at a desk with a KVM switch between two computers. MXBar is a personal tool, never distributed. Day to day they glance at the menu bar for battery levels and the camera's state, open the camera page or floating preview before calls to check framing and pick a profile, and set the mice up once, opening the window only occasionally afterwards.

## Product Purpose

A native macOS app for exactly three Logitech devices (MX Master 4 for Mac, MX Anywhere 3S, MX Brio) that replaces Logi Options+ on this Mac. It sits on the unchanged OpenLogi agent for the mice and talks to the camera directly. Success is that Options+ is never needed: settings stick across sleep and KVM switches, and checking the camera before a call takes one click from the menu bar.

## Positioning

Options+ does the job and its pages are tabbed sensibly, but it is clunky, slow and heavy, needs an account to unlock features, sends telemetry, and has no menu bar access to a quick camera preview or settings. MXBar is local-only (no account, no telemetry), fast, scoped to these three devices, and lives in the menu bar with a floating camera preview and a global shortcut.

## Operating Context

- Menu bar extra plus a main window that opens on a home page of the three devices, a floating always-on-top camera preview (hidden from screen capture), and a Settings window.
- The Brio and the Bolt receiver sit on the KVM hub, so devices disconnect and reconnect on every switch; mice also sleep. Asleep, disconnected and agent-not-running are everyday states, not edge cases.
- The camera may be in use by FaceTime or another call app while MXBar shows its preview.

## Capabilities and Constraints

- Mouse settings: DPI with presets, SmartShift (mode, threshold, ratchet force), scroll direction, wheel resolution, smooth scrolling, haptic panel press force (MX Master 4), hold Back/Forward for horizontal scrolling (MX Anywhere 3S). Remapping and per-app profiles come in Phase 4.
- Camera: live preview, FOV presets (90/78/65°), exposure, colour and focus controls, built-in and saved profiles, resolution and frame rate that also apply to other apps using the camera. HDR is always forced off and never shown.
- Native SwiftUI on macOS 26; native controls (switches, sliders, pickers) are kept.
- Not in scope: other devices, Easy-Switch, Flow, the Actions Ring, Show Mode, an HDR toggle, accounts or telemetry of any kind.

## Brand Commitments

- Name: MXBar. Its own icon (in Phase 5); OpenLogi's `design/` art is proprietary and not used.
- Devices are shown with Logitech's own renders, fetched at runtime from OpenLogi's public asset mirror into MXBar's cache on this Mac and never committed or distributed. MXBar is personal and never shipped. No photos of the devices; SF Symbols stand in where a render would be too small (the menu bar panel) or can't be fetched.

## Evidence on Hand

None needed: there is no marketing surface. Do not invent device imagery, testimonials or claims.

## Product Principles

1. Glanceable first: the menu bar answers "is everything connected and charged, and how do I look?" without opening a window.
2. Fast and light: nothing waits on decoration; a little purposeful animation is welcome, heavy motion is not.
3. Honest state: always show what the device actually reports, including asleep, disconnected and in-use states.
4. Only what these three devices need: no generic device chrome, no upsells, no accounts.
5. Better than a plain settings form, still unmistakably a Mac app.
