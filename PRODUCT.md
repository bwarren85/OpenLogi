# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

## Users

One person: the owner, at a desk with a KVM switch between two computers. MXBar is a personal tool, never distributed. Day to day they open the menu bar panel when about to go into a call, or during one, to see how they look and adjust the key light. They notice there when a mouse's battery is low. The camera, once framed, and the mice are set up once, and the window is opened only occasionally afterwards.

## Product Purpose

A native macOS app for exactly three Logitech MX devices: MX Master 4 for Mac, MX Anywhere 3S and MX Brio. A key light (Neewer GL25B) belongs to the camera: it's how the Brio's picture is lit, not a device MXBar manages. MXBar replaces Logi Options+ on this Mac, and the light's own app. It sits on the unchanged OpenLogi agent for the mice and talks to the camera and the light directly. Success is that neither vendor app is needed: settings stick across sleep and KVM switches, the light comes on with the camera, and checking the picture and the light before a call takes one click from the menu bar.

## Positioning

Options+ does the job and its pages are tabbed sensibly, but it is clunky, slow and heavy, needs an account to unlock features, sends telemetry, and has no menu bar access to a quick camera preview or settings. MXBar is local-only (no account, no telemetry), fast, scoped to these three devices and the camera's light, and lives in the menu bar with a floating camera preview and a global shortcut.

## Operating Context

- Menu bar panel (live camera preview, key light controls, mouse battery levels) plus a main window that opens on a home page of the three Logitech devices, a floating always-on-top camera preview (hidden from screen capture), and a Settings window.
- The Brio and the Bolt receiver sit on the KVM hub, so devices disconnect and reconnect on every switch; mice also sleep. Asleep, disconnected and agent-not-running are everyday states, not edge cases.
- The camera may be in use by FaceTime or another call app while MXBar shows its preview.
- The key light's USB dongle plugs into the MacBook and can be unplugged. The light never reports its state, so MXBar shows what it last sent.

## Capabilities and Constraints

- Mouse settings: DPI with presets, SmartShift (mode, threshold, ratchet force), scroll direction, wheel resolution, smooth scrolling, haptic panel press force (MX Master 4), hold Back/Forward for horizontal scrolling (MX Anywhere 3S). Remapping and per-app profiles come in Phase 4.
- Camera: live preview, FOV presets (90/78/65°), exposure, colour and focus controls, built-in and saved profiles, resolution and frame rate that also apply to other apps using the camera. HDR is always forced off and never shown.
- Key light, as part of the camera: brightness and colour temperature, by hand or automatically: on with the camera, dark when it stops, following one curve through the day that moves with sunrise and sunset. MXBar offers to keep a level set by hand, so the curve learns. Its everyday controls are in the menu bar panel and its set-once options in the Lighting card on the camera page; Settings has none.
- Sunrise and sunset come from a city picked by search. The search text goes to Apple's Maps service, the only thing the light sends anywhere; there's no Location permission.
- The menu bar panel has no camera controls and no mouse settings.
- Native SwiftUI on macOS 26; native controls (switches, sliders, pickers) are kept.
- Not in scope: other devices, Easy-Switch, Flow, the Actions Ring, Show Mode, an HDR toggle, accounts or telemetry of any kind.

## Brand Commitments

- Name: MXBar. Its own icon (in Phase 5); OpenLogi's `design/` art is proprietary and not used.
- Devices are shown with Logitech's own renders, fetched at runtime from OpenLogi's public asset mirror into MXBar's cache on this Mac and never committed or distributed. MXBar is personal and never shipped. No photos of the devices; SF Symbols stand in only where a render can't be fetched.

## Evidence on Hand

None needed: there is no marketing surface. Do not invent device imagery, testimonials or claims.

## Product Principles

1. Glanceable first: the menu bar answers "how do I look?" without opening a window. Mouse battery levels stay there so a dying mouse isn't a surprise.
2. Fast and light: nothing waits on decoration; a little purposeful animation is welcome, heavy motion is not.
3. Honest state: always show what the device actually reports, including asleep, disconnected and in-use states. The key light reports nothing, so show what MXBar last sent and never imply more.
4. Only what these three devices and the camera's light need: no generic device chrome, no upsells, no accounts.
5. Better than a plain settings form, still unmistakably a Mac app.
