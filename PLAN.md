# MXBar: build plan

Working title. Rename before Phase 1 if you want something else (the name goes into the bundle ID).

A native SwiftUI macOS app for three Logitech devices, sitting on top of the unchanged OpenLogi agent (github.com/AprilNEA/OpenLogi, MIT/Apache-2.0, forked at v0.9.0, December 2026). A key light that belongs to the camera (added in Phase 8) lights the MX Brio's picture; MXBar drives it itself.

## Devices (the only ones supported)

| Device | Connection | Notes |
|---|---|---|
| MX Master 4 for Mac | Logi Bolt receiver on the Alienware AW3926QW KVM hub | Haptic panel is remapped (Mission Control / desktops). Easy-Switch button unused. |
| MX Anywhere 3S | Bluetooth (sometimes via a USB Bluetooth dongle) | Away-from-home mouse. Paired in macOS Bluetooth settings, so no pairing UI. Bolt would also work through the agent with no extra code, but isn't a target. |
| MX Brio | USB (assumed on the KVM hub too) | Every KVM switch disconnects and reconnects it. |

The MX Brio's picture is lit by a **Neewer GL25B key light** (added in Phase 8), through a Neewer 2.4G USB dongle (vendor `0x0581`, product `0x011D`) plugged into the MacBook. It belongs to the camera and isn't a fourth device: brightness and colour temperature only, and it never reports its state.

## Non-goals

- Windows and Linux
- Keyboards, Litra lights, headsets, Caps Lock OSD
- Unifying receivers, the receiver picker, Logitech Flow
- Easy-Switch UI
- The Actions Ring overlay (don't bundle the `openlogi-overlay` binary at all)
- Show Mode and HDR controls in the UI (HDR is only ever forced **off**, see Phase 2)
- A virtual camera (a resolution the user picks in MXBar does reach other apps, since they share the camera's one feed)
- Upstream's generic device-asset sync and generic hotspot geometry

## Architecture

```
┌─────────────────────────┐   UniFFI (Swift bindings)   ┌───────────────────────────────┐
│  MXBar.app (SwiftUI)    │ ──────────────────────────► │ mxbar-bridge (Rust staticlib) │
│  menu bar + main window │                             │  links openlogi-ipc client,   │
│  floating preview panel │                             │  openlogi-core config types,  │
│  AVFoundation preview   │                             │  openlogi-camera (UVC)        │
│                         │                             └──────────────┬────────────────┘
└─────────────────────────┘                                            │ tarpc/bincode, local socket
                                                                       ▼
                                                      ┌──────────────────────────────────┐
                                                      │ openlogi-agent (unchanged)       │
                                                      │ HID++ over Bolt/BT, input hook,  │
                                                      │ remaps, per-app profiles         │
                                                      └──────────────────────────────────┘
```

Key facts from reading the upstream code:

- The agent owns all HID++ I/O, the input hook, remap execution and per-app profile switching. The GPUI desktop app (`crates/openlogi-desktop`) is a pure IPC client. MXBar replaces only that process.
- The IPC is tarpc over bincode, positional and strictly versioned (`PROTOCOL_VERSION` 46 at fork time, bumped every release). Swift never speaks it directly; the bridge compiles against the same crates, so wire changes upstream are absorbed by rebuilding.
- The bridge connects with `openlogi_ipc::client::connect_as(ClientKind::Gui)`. `Gui` is the only kind that arms a dormant agent.
- The camera is **not** in the agent. The desktop app links `openlogi-camera` in-process (AVFoundation capture + IOKit UVC controls). MXBar does the same through the bridge for controls, and does the preview natively in Swift.
- Config is one TOML file. Edits go through `openlogi-core` types (including `camera_profiles` / `camera_controls` per device), then `reload_saved_config_with_verdict` over IPC.
- The agent's own menu bar item lives in the agent (`status_item.rs`). Turn it off with the `show_in_menu_bar = false` app setting so MXBar's icon is the only one.
- When the overlay binary isn't packaged, the agent logs "overlay disabled" and carries on.
- Upstream ships `openlogi-agent-mock`, a scripted agent on the dev socket, for UI work without hardware.

## Phase 0: setup

1. Fork AprilNEA/OpenLogi on GitHub (web UI), clone it to `~/Developer/MXBar`, add the original as the `upstream` remote.
2. Install Xcode from the App Store. Rust comes from rustup; `rust-toolchain.toml` pins the version (1.99). Claude Code can set this up inside the project.
3. Install the official OpenLogi release once, so the agent is installed and has its Input Monitoring and Accessibility grants. MXBar talks to this agent until Phase 5 bundles its own.
4. **Keep Logi Options+ installed until Phase 2's snapshot work is done.** It's the reference for finding the HDR and FOV commands. Only one app can own the Bolt receiver, so quit the OpenLogi agent whenever Options+ is running, and the reverse.

## Phase 1: bridge + skeleton

- New crate `crates/mxbar-bridge`: `crate-type = ["staticlib"]`, UniFFI proc-macros. The only upstream edit is adding it to `members` in the root `Cargo.toml`.
- Bridge surface v1: connect / connection state, inventory (device list, battery, connection type), observe loop pushed to Swift as callbacks.
- Build script that produces the static library + generated Swift and an XCFramework the Xcode project links.
- `app/MXBar.xcodeproj`: SwiftUI, deployment target macOS 26, `MenuBarExtra` + main window with a sidebar listing the three devices.
- Works against the mock agent and the real installed agent.

**Done when:** MXBar shows both mice's battery and the Brio's presence, live, with the official OpenLogi GUI quit.

## Phase 2: MX Brio

### 2a: vendor-control snapshot tool (do this first, with Options+ still installed)

- Small CLI in the bridge crate: list the Brio's UVC extension units from its descriptors, `GET_CUR` every selector, save a snapshot, diff two snapshots.
- Method: snapshot → change one setting in Options+ → snapshot → diff. Repeat 2–3 times per setting to confirm.
- Targets: **HDR on/off** and **FOV 65° / 78° / 90°**.
- Write findings to `docs/brio-xu.md` (unit GUID, selector, length, values).
- Before uninstalling Options+, test whether HDR-off survives a KVM switch (Options+: HDR off → quit → switch KVM away and back → check the image in Photo Booth). Record the result.
- If selectors can't be read back, fall back to a USB capture from a Windows machine. Don't block the phase on it.

### 2b: camera panel

- Standard UVC controls via `openlogi-camera`: zoom, pan, tilt, focus (+auto), exposure (+auto), white balance (+auto), brightness, contrast, saturation, sharpness, gain, backlight compensation, tint, anti-flicker, low-light compensation.
- **FOV presets** 90° / 78° / 65°: the real vendor command if 2a found it, otherwise three zoom presets. Same UI either way.
- **HDR forced off** on every connect/reconnect if 2a found the command. No HDR toggle in the UI.
- **Preview resolution + frame rate picker** from the modes the camera reports (upstream has this), clearly labelled as preview-only. Keep upstream's slow-USB-link warning (the Brio is on a monitor hub).
- Layout: large preview on top; controls grouped **Framing / Exposure / Colour / Focus** (same grouping as Options+).
- Profiles: upstream's Default / Streaming / Video call plus custom snapshots, stored via `openlogi-core` camera profiles.
- **Re-apply the active profile on reconnect.** MXBar watches for the Brio reappearing (KVM switch, replug) and writes the profile straight away. Upstream only re-applies when its camera panel opens.

### 2c: floating preview panel

- An `NSPanel` (not a menu bar popover), opened from the menu bar and closed only by you.
- Shows on all desktops and over full-screen apps (desktops are switched constantly with the haptic panel).
- Remembers position and size; resizes at a locked aspect ratio; optional corner snapping.
- Doesn't change the camera's format if another app already has the camera, unless the user picks a resolution (which then applies to that app too).
- Excluded from screen sharing (test on the current macOS; newer capture paths may ignore it).
- Mirror and framing-grid toggles (preview only).
- Global keyboard shortcut to toggle it, so a mouse button can trigger it through the agent's custom-shortcut action.

**Done when:** the Brio is fully controllable without Options+, settings survive KVM switches, and the pop-out preview behaves as above.

## Phase 3: pointer settings (both mice)

- DPI (presets + slider), pointer speed, report rate if offered
- SmartShift wheel mode + sensitivity (+ force on the MX Master 4)
- Scroll direction, wheel resolution, smooth scrolling
- MX Master 4 haptic panel press force
- MX Anywhere 3S: hold Back/Forward + wheel for horizontal scroll (it has no thumb wheel)

**Done when:** every setting round-trips (write → agent confirms → UI shows the read-back value).

## Phase 3b: UI pass (added 21 Dec 2026)

- Start with an Impeccable critique of the current screens: menu bar menu, mouse pages, camera page, floating preview, Settings.
- Move past plain settings forms while keeping native controls (switches, sliders, pickers): a header for each device (picture, name, connection, battery), grouped sections that read as cards, and a preview-led camera page.
- Menu bar menu as a glanceable panel: batteries, camera profile, preview toggle.
- Device pictures: SF Symbols, or simple drawings in MXBar's own style. No Logitech product images (see the decisions log).
- Sets the visual style Phase 4's mouse layouts build on.

**Done when:** the user signs off the look on every screen.

## Phase 4: remapping + per-app profiles

- Hard-coded SwiftUI layouts, one per mouse (no generic geometry):
  - MX Master 4: left, right, middle, back, forward, thumb wheel, gesture button, haptic panel, button behind the wheel
  - MX Anywhere 3S: left, right, middle, back, forward, button behind the wheel
- Shared action inspector: tap and hold actions, gestures where the control supports them, custom shortcuts.
- Per-app profiles per device.
- MXBar's default for the haptic panel is **Mission Control** (plus Previous/Next Desktop gestures if they match the current Options+ setup; confirm first). Never write upstream's default (`ShowActionsRing`).
- Remove "Actions Ring" from the action picker.
- Menu bar menu: both mice's batteries, camera profile switcher, preview toggle.

**Done when:** the current Options+ mapping is reproduced on both mice, and switching apps switches profiles.

## Phase 5: packaging

- Embed `openlogi-agent` (built from the fork) as a helper with its own bundle identity, launched the way upstream does it, so its Input Monitoring / Accessibility grants persist across rebuilds. Copy upstream's `xtask` bundling logic for the helper and plist tables; leave Sparkle out.
- Don't bundle `openlogi-overlay`.
- Login item so MXBar and the agent start at login, visible in the menu bar.
- Sign the app and the agent helper with Xcode's free **Personal Team** certificate (Xcode → Settings → Accounts, sign in with your Apple ID). Not ad-hoc: an ad-hoc signature changes on every build, which makes macOS forget the Input Monitoring and Accessibility grants each time.
- Install the built app to `/Applications`; uninstall the official OpenLogi.

**Done when:** MXBar and its agent start at login on your own Macs, and rebuilding and reinstalling doesn't ask for permissions again.

## Phase 6: per-app scrolling and app tests (added 22 Dec 2026)

- Scroll speed, smooth scrolling and wheel mode per app on the MX Master 4, switched by MXBar when the app comes to the front.
- A unit test target for the app (`scripts/test-app.sh`).
- The checks left over from earlier phases: mouse sleep and wake, and the floating preview in a video call.

**Done when:** a game's scroll settings apply in the game and the normal ones return afterwards, including after a crash or a KVM switch. Signed off 22 Dec 2026.

## Phase 7: first-install reliability and review fixes (added 22 Dec 2026)

- A fresh clone builds with the install and test scripts.
- MXBar says which permission its agent is missing, restarts a stopped agent and writes a new mouse's default buttons.
- The bugs from the 22 Dec review, and accessibility fixes (`docs/plans/phase-7.md`).

**Done when:** a new install says plainly what it is waiting for and the review's bugs are fixed. Installed 22 Dec 2026; sign-off pending. Still to check: the window at login, and switch bounce on the MX Anywhere 3S.

## Phase 8: key light and camera-first menu bar panel (added 22 Dec 2026)

- MXBar drives a Neewer GL25B key light through its USB dongle: by hand, with the MX Brio (on when it streams, dark when it stops), and with a colour temperature and brightness that follow the time of day.
- The menu bar panel becomes the live preview and the light, with the mice reduced to their battery levels. Nothing is added to the main window; the light's set-once options go in Settings.
- Pure Swift in `app/`, with no bridge change (`docs/plans/phase-8.md`; the light's protocol is in `docs/plans/phase-8-brief.md`).

**Done when:** a call in any app lights the light and ending it goes dark, the panel's controls drive the light, and the user signs off the panel's look.

## Phase 9: the light belongs to the camera, and a round of polish (added 22 Dec 2026)

- The light's set-once options move from Settings to a Lighting card on the camera page, built around one curve through the day. MXBar offers to keep a level set by hand, so the curve learns.
- The panel's light controls, the menu bar icon, the floating preview and the mouse page's wording are redrawn (`docs/plans/phase-9.md`).

**Done when:** the light follows the drawn curve, everything set before still applies, the look matches the chosen mockups, and the user signs off. Built 23 Dec 2026; install, hardware checks and sign-off pending (Results in `docs/plans/phase-9.md`).

## Phase 10: the main window's stage (added 23 Dec 2026)

- The home page and pushed device pages become one stage per device: device tabs in the toolbar, the mouse's button map or the camera's picture filling the window, settings in floating glass panels, and profiles in a bottom bar (`docs/superpowers/specs/2026-12-23-main-window-stage-design.md`, `docs/plans/phase-10.md`).
- The deployment target rises to macOS 27.

**Done when:** every setting is still there, the camera's picture is whole and keeps running through a resize, and the user signs off the look. Built 23 Dec 2026; hardware checks and sign-off pending.

## Phases 11 to 13: the "First light" redesign (added 1 Jan 2027)

The owner's approved direction for three screens, in `docs/emmex-redesign/`. It changes views only: the camera session, the light's automation and transport, the bridge, the agent and the supported devices stay as they are. Built on the branch `feat/emmex-redesign`, one phase at a time, each reviewed in the installed app before the next starts. Not merged until the owner approves the whole.

- **Phase 11, the menu bar panel** (`docs/plans/phase-11.md`): nothing over the picture; a status row under it that says when the camera is starting; a fixed place beside each light level for "Auto" or Use Auto; one line under the sliders saying how long the levels last.
- **Phase 12, the MX Brio page** (`docs/plans/phase-12.md`): one glass inspector with Frame, Light and Image sections under a picker that stays put; Light leads with the two levels; a point's editor is titled with its time; a line under the bottom bar says which profile camera changes save to.
- **Phase 13, the mouse page** (`docs/plans/phase-13.md`): the mouse's own render stays the button map, with its dots clickable; the app being edited is named in a menu above the map, and only that app's buttons ever show under its name; a button an app changes says "<App> only"; the settings are one glass inspector that leads with what the open app changes, then All Apps, with Scrolling, Wheel & Panel and Advanced closed until opened; in a narrow window the settings are tucked away so the map has the stage.

**Done when:** each phase passes its rows of `docs/emmex-redesign/CHECKS.md` on the owner's hardware and the owner signs it off. Phase 11 built 1 Jan 2027 and signed off the same day away from the desk, from a Debug window of its states; its checks on the real camera and light, and two choices left open, are listed at the end of `docs/plans/phase-11.md` and are still to do. Phase 12 built 1 Jan 2027 with the camera and the light's dongle away from the Mac, so it was checked in the Debug states window and on the page without a camera; the owner moved on to Phase 13 the same evening without a camera to look at it with, and what's left for the desk is at the end of `docs/plans/phase-12.md`. Phase 13 built 1 Jan 2027 against the mock agent, which supplies the two mice; it was checked on the real page at four window sizes and in the Debug states window, and what needs a hand on the real mouse is at the end of `docs/plans/phase-13.md`. It's the last phase: the whole redesign waits on the branch `feat/emmex-redesign` for the owner's approval before anything is merged into `master`.

## Phase 14: stabilisation after the independent review (added 2 Jan 2027)

An independent review of Phases 11 to 13 from source, with no Xcode and no hardware, raised seven findings. Each was checked against the code before anything changed; all seven held, and none needed a change under `crates/`. The phase fixes them, adds the tests that would have caught them, settles two unfinished-drag gaps found on the way, and changes no look or interaction beyond what a fix needed. Plan, verdicts, commits and results are in `docs/plans/phase-14.md`.

- The preview never chooses the camera's format unless the camera is known to be free or a resolution was just picked. "Can't tell" is treated as in use, and without the camera's configuration lock the preview only starts on a camera known to be free.
- Replies from an earlier camera connection, and replies to a button read made before the profile shown was chosen, change nothing on screen.
- The button map's labels can't overlap; a crowded column shortens its gesture labels. A mouse's page tucks its settings away below 1060 pt.
- An app's thumb wheel is described as the pair it's saved as, and the line under the map claims ownership, not difference.
- A saved hold-to-scroll change re-reads the other place it shows (latent: only the hidden MX Anywhere 3S has the setting).
- A curve or framing drag whose view goes away before it's let go is saved.

**Done when:** the owner has run the desk checklist at the end of `docs/plans/phase-14.md` on the real MX Master 4, MX Brio, KVM and key light, and approves the branch for merging. Built 2 Jan 2027; tests and a Debug build pass; nothing that needs the hardware has been reported as passed.

## Phase 14.1: final corrective pass (added 2 Jan 2027)

A second independent review, of Phase 14, raised five more findings. All five held. Plan, verdicts, commits, results and the desk checklist of the time are in `docs/plans/phase-14-1.md`.

- Who has the camera is asked again with its lock held, right before the format is chosen, and no preview starts without the lock.
- A framing gesture, a slider and a call still waiting belong to the camera connection they were made on, and do nothing to the next.
- A drag of the curve is one step to undo even when Escape is pressed during it.
- A button changed while the hold-to-scroll settings are first being read is followed by another read (latent, as in Phase 14).
- After a refused preview the Format controls offer only what can be picked, and claim nothing about a resolution.

**Done when:** as Phase 14.2, whose checklist replaces this phase's and every earlier one.

## Phase 14.2: final camera reliability (added 2 Jan 2027)

A third independent review raised five more findings; all held. Plan, verdicts, commits, results and **the one checklist to follow at the desk** are in `docs/plans/phase-14-2.md`.

- No change waiting for one camera is made to another, the saved profiles and resolution included.
- A turn of the wheel that hasn't been saved yet gives way to whatever sets the zoom after it.
- A resolution just picked isn't undone by settings read before it, and one that couldn't be saved gives way to what's saved.
- Hold-to-scroll is read again after a failed catch-up (latent), and the resolution menu is off when it has nothing in it.

**Done when:** the "before merging" checks in `docs/plans/phase-14-2.md` pass on the real MX Brio and KVM, and the owner approves the branch for merging.

## Phase 14.3: whose resolution the preview opens at (added 2 Jan 2027)

A fourth independent review left two findings, both about the preview's resolution; both held. Verdicts, changes and results are in `docs/plans/phase-14-3.md`. The desk checklist is still the one in `docs/plans/phase-14-2.md`.

- A camera never starts at a resolution saved for another.
- A pick that couldn't be saved, or was cut short by the camera going, is forgotten even when nothing is known to be saved.

**Done when:** as Phase 14.2.

## Optional / backlog

- Developer ID signing + notarisation, only if a future work Mac needs it (requires paid Apple Developer Program membership). Without it, the app won't open on a Mac that isn't yours without workarounds IT may not allow.
- Auto-framing (Center Stage style, with user-set head position) as a virtual camera: MXBar crops the Brio's 4K picture itself, smoothly, and offers it as "MXBar Camera" for call apps to pick. Needs the paid Apple Developer Program, because a camera extension is a system extension and the free Personal Team can't sign one. Driving the camera's own pan and tilt was tried and rejected: it moves only in whole-degree hops (about 0.1 s per change), which looked too jumpy.
- Bolt pairing sheet for one receiver: pair (with the button-click authentication), unpair, list slots and clear stale pairings. The agent already supports all of it.

## Risks

| Risk | Mitigation |
|---|---|
| Brio vendor selectors not readable back (2a) | Windows USB capture. FOV falls back to zoom presets; HDR-off may persist on the camera anyway. |
| Upstream churn (pre-1.0, protocol bumps every release, `openlogi-core` types change) | Never edit upstream crates. Rebase on upstream regularly; bridge fixes are the only expected conflicts. |
| TCC permissions reset on every rebuild | Resolved in Phase 5: the embedded MXBar Agent helper, signed with the Personal Team certificate, keeps its grants across reinstalls. |
| Work Mac blocks the app (MDM, Input Monitoring/Accessibility) | Deferred. MXBar needs macOS 27 (Phase 10); add Developer ID + notarisation from the backlog if a work Mac ever needs it, and ask IT first. |
| Preview capture changes the format another app gets | Only set the device format while another client holds the camera when the user picks a resolution; never automatically. |

## Decisions log (21 Dec 2026)

- macOS 27 (22 Dec, Phase 5): users can't add apps to Accessibility, so MXBar Agent gets it through Privacy & Security > System & App Protection Override. MXBar Agent must never draw its own menu bar icon: macOS then links MXBar's menu bar switch to the agent, and the switch stops hiding MXBar's icon (`docs/plans/phase-5.md`).

- Auto-framing is dropped (after Phase 4). The camera's pan and tilt move only in whole-degree hops, and a hop test on the MX Brio looked too jumpy for calls. Smooth framing needs a virtual camera, which needs a paid Apple developer account; it's in the backlog. Packaging is Phase 5 again.

- SwiftUI app over the unchanged OpenLogi agent, via a UniFFI Rust bridge. `openlogi api` (JSON CLI) is too thin.
- Device scope: MX Master 4 for Mac (Bolt), MX Anywhere 3S, MX Brio. No other devices. (Phase 8 adds the Neewer GL25B key light.)
- Drop Easy-Switch, Flow, Unifying, the receiver picker, the Actions Ring overlay, Show Mode, and the HDR toggle.
- Upstream GPUI GUI is dropped entirely by Phase 5.
- HDR is forced off on reconnect if the command is found.
- FOV presets: vendor command, with zoom presets as the fallback.
- Preview resolution picker kept. Since Phase 2 a picked resolution also applies to other apps using the camera, at the user's request; MXBar never changes it on its own.
- Auto-framing dropped: see the first entry above.
- No Apple Developer Program for now: sign with the free Personal Team certificate. Notarisation moves to the backlog until a work Mac needs it.
- No Logitech product images: Logitech's Assets License only allows them for promoting Logitech products by authorised sellers. The user chose SF Symbols (or MXBar's own drawings) over photographing the devices. The GitHub fork is public, so anything committed is published.

Phase 8 (22 Dec 2026):

- Key light control and automation are built into MXBar, not a separate app. The light is pure Swift, with its state in `UserDefaults`.
- The colour temperature follows the time of day. No tuning from the camera's picture: the light and the camera would keep correcting each other.
- On is "send a brightness" and off is brightness 0. The toggle command (`0x85`) and the power command (`0x81`) aren't used, so nothing can drift out of step with a light that never reports its state.
- The menu bar panel is preview, light and mouse battery levels. No mouse rows and no camera controls: field of view and the camera profile chips stay on the camera page.
- The preview starts as soon as the panel opens, even though that turns on the Brio's LED and, with the automation on, the light. The automation's switch is in the panel.
- Nothing is added to the main window. Set-once options go in Settings.
- Brightness has an Auto mode, on by default, which replaces the one remembered brightness. It follows the time of day (10% at night, 80% by day, 2-hour blends). A brightness set by hand lasts until the light next goes dark. A switch in Settings turns it off, which brings back the one remembered brightness. (Details in `docs/plans/phase-8.md`.)
- No room light sensor. Reading a HomeKit lux sensor through a shortcut was built and removed the same day: the user doesn't trust the sensor.
- The KVM switching the Brio away mid-stream counts as the camera stopping: the light goes dark after the grace period.
- Schedule: 5600 K by day, 3200 K in the evening, with fixed 60-minute blends. It also runs when the light is on by hand with the camera off.
- The location for sun times is typed in, not read from Location Services. Without one, sunrise is 07:00 and sunset 19:00, and Settings says so.
- Mouse batteries always show, small: amber under 30%, with a stronger low treatment under 15%. A mouse is named only when two are connected.
- Moving the brightness slider while the light is off switches it on. Moving the temperature slider while it's off only saves the value for the next switch-on.
- A temperature set by hand lasts until the light next goes dark, then Auto resumes. An "Auto" button returns to it sooner.
- When the dongle is plugged in and MXBar last left the light on, it re-sends the temperature and brightness once. If it last left it dark, it sends nothing.
- On quit and on sleep, a light the automation switched on goes dark straight away. If that proves unreliable on hardware, it's documented instead.
- Impeccable is retired. UI work uses `DESIGN.md` and the installed SwiftUI skills.
- The menu bar icon is AppKit's (`NSStatusItem` and a panel), not `MenuBarExtra`, so a right click can open a menu with Open MXBar, Settings and Quit. The panel's footer became a More button with the same menu.

Phase 9 (22 Dec 2026), which replaces the Phase 8 entries it contradicts:

- MXBar is for three MX devices. The key light is part of the camera's setup, so it has no page: everyday controls in the panel, the curve and the same sliders in the camera page's Lighting card, and from 23 Dec 2026 the city and channel in a Key light section in Settings.
- One curve through the day drives brightness and temperature together: 2 to 12 points (8 until 23 Dec 2026), each an offset from sunrise or sunset, joined by a smooth curve that never overshoots. The default has ten: the temperature follows the sun's height the way Home Assistant's Adaptive Lighting does, from 3200 K at the horizon to 5600 K, and the brightness rises with it from 10% overnight to 95%. A saved curve never changed from the first default (four points, 10% and 3200 K to 80% and 5600 K) is replaced by it.
- "Adjust brightness automatically" is removed. The curve always drives Auto, and a value set by hand still holds until the light next goes dark.
- "Turn on with the camera" is on by default and lives only in the Lighting card. Switching the light off by hand still holds until the camera next stops.
- MXBar offers to keep a hand-set value that has been steady for 10 seconds and is well off the curve: one quiet line in the panel, with Undo after keeping.
- The location comes from a city search. The search text goes to Apple's Maps service; there are no typed coordinates and no Location permission.
- The menu bar icon shows light, camera and low battery at one fixed width. The floating preview stays MXBar's own window, hidden from screen sharing, with the feel of the system's picture in picture.
- The mouse page's cards are Pointer, Scrolling, Wheel & Panel and Advanced. Tracking speed stays in DPI and can be typed. The home page stays, with no sidebar.

Phase 10 (23 Dec 2026), which replaces the entries it contradicts:

- The window is the open device's stage, chosen from mockups over a sidebar and over a light refresh of the home page. There's no home page: devices are tabs in the system toolbar, the device fills the window, its settings float at the trailing edge and its profiles sit in a bottom bar.
- macOS 27 only: MXBar no longer runs on macOS 26.
- A fresh launch opens on the first shown device, so opening the window at launch never starts the camera, or the key light with it. The device last shown isn't remembered across launches.
- Settings are in glass panels, with a still grey light behind them at half the strength first tried. The camera's picture glows in the window behind the stage.
- The window has a tab for each device in `DeviceID.shown`: the MX Master 4 and the MX Brio, and the MX Anywhere 3S when it's added back.

Phase 11 (1 Jan 2027), which replaces the entries it contradicts:

- The redesign in `docs/emmex-redesign/` is the direction where it differs from `DESIGN.md`, which is brought into line phase by phase.
- Nothing is drawn over the panel's picture. The camera's status and Pop Out are a row under it, and the row says "Starting camera…" until the preview runs.
- The capsule sliders keep their drawing. Beside each value there's a fixed place for "Auto" or a Use Auto button, and one line under both sliders says how long the levels last. The Keep offer takes that line's place when the model has one.
- The status row's text is 12 pt in, in line with the cards' text, not the 8 pt the redesign drew.
- At each phase's review the branch is installed over the app in `/Applications` with `scripts/install.sh`. Going back is the same script from `master`.
- The inspector in Phase 12 is one glass surface with headed groups, which takes back Phase 10's separate glass panels.

Phase 12 (1 Jan 2027), which replaces the entries it contradicts:

- The camera's settings are one glass inspector the column's full height, with Frame, Light and Image sections. The picker never scrolls; the section scrolls inside the glass and stops at a hairline under the picker. The mouse pages keep separate panels until Phase 13.
- The section shown is Frame on a first visit and is kept while the window is open, never saved. Without the camera it's Light, with the picker dimmed in place. The earlier section comes back with the camera unless the light was changed or a point picked meanwhile. The light going dark on its own after the camera leaves doesn't count as a change.
- The light's levels lead the Light section, above "Turn on with the camera" and the curve. A point's editor is titled "Light at" its time.
- A selected point and the curve's undo are held by the page, so they last through a change of section and hiding the panels. ⌘Z undoes the curve from any section.
- "Camera changes save to" a profile of the owner's is a line under the bottom bar, with its room kept whenever there's such a profile to choose. Built-in profiles and Custom say nothing.
- The segmented picker keeps the system's own width, centred, not the full width the redesign drew.
- No new shortcuts, settings or menu commands for sections.

Phase 13 (1 Jan 2027), which replaces the entries it contradicts:

- The app whose buttons and scrolling are being edited is named in an "Editing" menu above the button map, beside a "Buttons" heading. The apps capsule under the map is gone, and a mouse's page has no bottom bar.
- Buttons only show, and can only be edited, under the app the menu names. Between choosing an app and its buttons arriving there's a spinner, never the app before's buttons.
- A button's dot on the mouse opens its editor as its label does. The dot is for the pointer only; the label is the one button per control for the keyboard and VoiceOver.
- In an app's profile nothing is dimmed. A button the app changes says "<App> only"; its editor is titled with the app ("Back · Safari"), lists what still follows All Apps, and says that a press of the app's own replaces the whole button there, hold and swipes included (the agent's rule, which the page used to describe the other way round).
- A mouse's settings are one glass inspector, as the camera's are: "Scrolling in <App>" first while an app is open on the MX Master 4, then "All Apps". No page has separate glass panels any more.
- Under All Apps the pointer's rows lead with no title of their own. Scrolling, Wheel & Panel and Advanced are disclosures, closed until opened and then remembered, each saying what it's set to while closed (the scroll speed; how the wheel turns; nothing for Advanced). Scrolling and Wheel & Panel used to be always open.
- Below 920 pt wide a mouse's settings start tucked away. The toggle, ⌃⌘I and the View menu open them over the map for the moment (until the width crosses 920 pt, another tab is chosen, the mouse goes or the window closes); that never changes the saved choice, and the camera's page still follows the saved choice at every width.
- The Editing menu's button shows the app's name alone. "(scrolling)" marks an app only in the menu's list.
- The MX Anywhere 3S gets all of this through the same views when its tab is shown again. It has no app scrolling group.

Phase 14 (2 Jan 2027), which replaces the entries it contradicts:

- When CoreMediaIO can't say whether another app is using the camera (it lists a camera a moment after the bridge reports it, which on the KVM is every time it comes back), the preview asks for up to 2 s and then treats the camera as in use: it runs at the format the camera has and says so in the Format note. Only a camera known to be free, or a resolution just picked, has its format set.
- If the camera's configuration lock can't be taken, the preview starts only on a camera known to be free. Otherwise it doesn't start and says why (busy in another app, or that it couldn't tell), with Try Again. It used to start anyway, which lets the session reset the camera's format.
- A mouse's page is narrow below 1060 pt, not 920: its settings start tucked away there, and it's crossing 1060 pt that puts them away again. The camera's page stays at 920. The window's width has one owner, and each page asks by its own measure.
- A column of labels too tall for the map shortens its gesture labels to the press and "and 4 swipes". The labels' type, lines and dots don't change, and the mouse is not replaced by a list.
- An app's thumb wheel stays a pair, as the bridge saves it, and the page says so. Letting one turn follow All Apps while the other doesn't would need the bridge to store the turns separately: a product decision, not made.
- The line under an app's map reads "Buttons marked “Safari only” have their own setting in Safari."
- A drag of a curve point, one of its sliders, or the camera's framing that is still held when its view goes away or is hidden (Escape, ⌃⌘I, ⌘W, another device's tab) is saved as if let go, with one undo step for the curve.
- A camera the agent reports under a new id is a new connection, even with no report of it gone in between.
- The redesign's documents claimed an app's holds and gestures follow All Apps. They carry dated corrections; the phase plans and their Results are left as written.

Phase 14.1 (2 Jan 2027), which replaces the entries it contradicts:

- Without the camera's configuration lock no preview starts, whoever has the camera and even for a resolution just picked. (Phase 14 let one start on a camera known to be free; but an unlocked session resets the format, and the camera can be taken while it starts.)
- The camera counts as free only if it was free both before the start and right before the format is chosen.
- What's made for one camera connection is never sent to the next by Emmex: a drag, a pinch, a waiting zoom, a slider, a queued call. Changes to the saved profiles alone still go through. A call already inside the bridge can't be called back, and the bridge sends it to whichever Brio is there; closing that would need the bridge to be told which connection a call is for. Not done.
- Escape during a drag of a point on the chart closes the point's sliders and leaves the drag alone: it's saved when it's let go, as its one step. Escape during a drag of one of the point's own sliders saves it. Phase 14's "one undo step" was not true of the first.

Phase 14.2 (2 Jan 2027), which replaces the entries it contradicts:

- A change to the saved profiles or the preview's resolution that's still waiting when the camera changes is dropped, like every other call. (Phase 14.1 let the profiles' through as "not the camera's". They are: the bridge saves them under the serial number of whichever camera is there when the call runs.) Nothing is said: the profile is still listed when the camera returns, and the change can be made again.
- What last set the zoom has the last word. A turn of the wheel waits 400 ms to be saved; a reset, a profile, a pinch or the slider in that time means it never is. Changing the field of view or moving the picture doesn't count.
- The preview's resolution in memory is the latest pick while it's being saved, and what's saved otherwise. A pick that can't be saved shows the error, and the next start uses what's saved; the preview already running isn't changed.
- (Phase 14.3) What's saved is kept for the camera that said so. Until a camera has said, its first automatic start waits, two seconds at most, and then opens at 720p. A Brio back under the same id doesn't wait, and nor does a pick.
- (2 Jan 2027) The note that 4K can stutter at 78° and 65° is gone from the Frame section: the owner no longer sees it. The measurement stays in `docs/brio-xu.md`.
