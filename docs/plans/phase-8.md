# Phase 8 plan: key light and a camera-first menu bar panel

Agreed on 22 Dec 2026. Built with Opus 5.6, reviewed at the end. Source: `docs/plans/phase-8-brief.md` (protocol, test vectors and hardware behaviour live there and are not repeated here).

## Context

The user has a Neewer GL25B key light on a 2.4 GHz USB dongle and wants MXBar to drive it: by hand from the menu bar, automatically with the MX Brio (on when the camera streams, dark when it stops), and with a colour temperature that follows the time of day. The menu bar panel is redesigned around that job: a quick place to get ready for a call and adjust during one. It becomes live preview + light, with the mice reduced to their battery levels. Nothing is added to the main window.

This widens MXBar beyond its three Logitech devices, which `CLAUDE.md` forbids today. The user has approved that; the docs change first.

No upstream crate and no bridge change: the light is pure Swift in `app/`, with its state in `UserDefaults`.

## Decisions (22 Dec 2026)

From the brief (§9), plus the answers given in planning:

- Camera profile chips leave the panel (with field of view). They stay on the camera page.
- One remembered brightness, not one per profile. (Changed the same day: see "Brightness Auto and the room sensor".)
- KVM switches the Brio away mid-stream: treated as a stop; the light goes dark after the grace period.
- Schedule defaults: day 5600 K, evening 3200 K, 60-minute blends. Blend length is fixed, not a setting.
- Mouse batteries: always shown, small; a stronger "low" treatment under 15% (the existing red threshold; amber under 30% stays).
- The schedule also runs when the light is on by hand with the camera off: whenever the light is on and set to Auto, re-check each minute.
- Impeccable is retired. UI work uses `DESIGN.md` and the installed SwiftUI skills (`swiftui-macos`, `swiftui-specialist`, `liquid-glass`, the accessibility specialists). `CLAUDE.md`'s workflow line is updated to say so.

Calls made in planning and agreed with the plan:

- Moving the brightness slider while the light is off switches it on (on = "send a brightness").
- Moving the temperature slider while the light is off only saves the value; it is sent ahead of the brightness at the next switch-on. (Avoids relying on the unverified "does a temperature command wake the light".)
- A manual temperature lasts until the light next goes dark (camera stop or switched off), then Auto resumes. An "Auto" button returns to it sooner.
- When the dongle is plugged in and MXBar last left the light on, it re-sends temperature and brightness once. If it last left it dark, it sends nothing.
- With no location entered, the schedule uses fixed times: sunrise 07:00, sunset 19:00, and Settings says so.
- On quit and on sleep, if the light is on because of the automation, MXBar sends brightness 0 straight away (no grace). If that proves unreliable on hardware it's documented instead.
- The battery line shows a short name per mouse only when two are connected.

## Design

### New files in `app/MXBar/` (the project uses synchronized folders, so no `project.pbxproj` edits)

| File | What it is |
|---|---|
| `KeyLightReport.swift` | Pure. `KeyLightCommand` (`.brightness(percent)`, `.temperature(kelvin)`), `KeyLightChannel` (`.all` = `0x58`, `.one(1…10)`), and `report(for:channel:) -> [UInt8]` (64 bytes, brief §4). No toggle or power commands. |
| `KeyLightDriver.swift` | Owns the `IOHIDManager` (vendor `0x0581`, product `0x011D`) with matching and removal callbacks; publishes `isDonglePresent` and the last send failure. Sends on one serial queue (`mxbar.keylight`), in order, as `CameraModel` does. Drag sends are throttled (start at 20 a second) and the final value always goes out; a fixed gap between reports (start at 50 ms). Conforms to a `KeyLightSending` protocol so tests can fake it. |
| `SunSchedule.swift` | Pure. NOAA sunrise/sunset for a latitude/longitude, and `kelvin(at:location:day:evening:calendar:) -> Int`: evening overnight, blend up over the 60 min after sunrise, hold, blend down over the 60 min before sunset, rounded to 100 K, clamped to 2900–7000. Polar day holds day, polar night holds evening. No CoreLocation. |
| `KeyLightAutomation.swift` | Pure state machine (a struct): events in, `[KeyLightCommand]` and a "start/cancel grace timer" request out. State: `brightness`, `isOn`, `temperatureMode` (`.schedule` / `.manual(kelvin)`), `automationOn`, `isStreaming`, `lastSentKelvin`. Events: camera started, camera stopped, grace elapsed, minute tick (with the scheduled kelvin), user set on/off, brightness, temperature, Auto, automation switch, dongle appeared, quitting/sleeping. Rules are brief §6.2 plus the decisions above. |
| `KeyLightModel.swift` | `@MainActor @Observable` glue: loads and saves settings in `UserDefaults` (injectable store), owns the driver, the grace timer (start at 4 s) and the minute timer, feeds the state machine, exposes what the views bind to (always "what MXBar last sent", never a read-back). |
| `KeyLightSection.swift` | The panel's light controls. |

### Edits to existing files

- `CameraLive.swift`: add an `onStreamingChanged` callback (the pattern `CameraModel.onPanel` and `AgentModel.onConnectionState` already use). Its `stop()` already sets `isStreaming = false` when the Brio goes, which gives "Brio disconnects = stop" for free.
- `MXBarApp.swift`: create `KeyLightModel` beside the other models, wire it to `model.cameraLive`, pass it to the menu bar panel and Settings.
- `AppLaunch.swift` (`AppDelegate`): `applicationWillTerminate` and `NSWorkspace.willSleepNotification` tell the light model.
- `MenuBarContent.swift`: rewritten (below). `MouseRow`, `BrioCard`, `BrioRow`, `AgentNotice` and the "No devices connected" line go. `ApprovalNotice`, `AgentSetupNoticeView` and `PermissionNoticeView` stay in the file because `MainWindow` uses them.
- `SettingsView.swift`: a "Key Light" section: day and evening temperature, latitude and longitude (with the fixed-times note when empty), channel (All or 1–10).
- `DesignKit.swift`: `MenuDevicePicture` goes if nothing else uses it. `BatteryMeter`, `StatusDot`, `SliderRow` and `.card()` are reused.
- Not touched: `MainWindow`, `CameraPanelView`, `CameraPreview` (its `attach()`/`detach()` and its "never change another app's format" rule are used as they are), `FloatingPreview`, anything in `crates/`.

### The panel (starting sketch for the design pass; the user signs off the real thing)

```
┌────────────────────────────────────┐
│ ┌────────────────────────────────┐ │
│ │                                │ │
│ │         live preview           │ │   LivePreview (existing view and states)
│ │ ● Live              ⧉ Pop out ⌥⌘P│ │   status + floating-preview button
│ └────────────────────────────────┘ │
│ Key Light                     [ ◉] │
│ Brightness                     40% │
│ ─────●──────────────────────────── │
│ Temperature      Auto · 4300 K     │   "Auto" is a button when overridden
│ ──────────●─────────────────────── │
│ Turn on with the camera       [ ◉] │
│ ⚠ MXBar Agent isn't running      › │   only when there is a problem; opens the window
│ MX Master 4  62% ▬   Anywhere  18% ▬│
│ ────────────────────────────────── │
│ Open MXBar   Settings…        Quit │
└────────────────────────────────────┘
```

States: Brio away (existing "The MX Brio isn't connected" message in the preview area, kept short; light controls still work); dongle missing (light section is one line saying so, no controls); camera access not granted (existing `LivePreview` states); camera in use by another app ("In use by another app" status, preview still shown); agent, permission or login-item problems collapse to one warning line that opens the main window, whose home page already shows the full notices.

## Steps, one commit each

1. **Scope docs.** `CLAUDE.md`: fourth device (GL25B via the Neewer dongle, light control only) in the intro, the scope rule and the quick reference; light state lives in `UserDefaults`, never the TOML; replace the Impeccable line with the SwiftUI skills. `PLAN.md`: device table, Phase 8 section, decisions-log entries (above and brief §9); "Litra lights" stays a non-goal. `PRODUCT.md`: Users, Purpose, Operating Context, Capabilities, and principle 1 becomes "how do I look?".
2. **Report builder**, test-first against the six vectors in brief §4.4 (checksum, 64-byte length, channel byte).
3. **Driver**: hot-plug, serial sends, throttle. Plus a Debug-only launch check (`MXBAR_LIGHT_CHECK`, like the existing `MXBAR_OPEN`) that logs whether the dongle opened and sends one brightness change.
   - **Hardware checkpoint A (user):** run the signed Debug build with the dongle in. If macOS asks for Input Monitoring, stop and discuss before going on.
4. **Schedule function**, test-first: midday, midnight, both blends, 100 K rounding, no location, polar day and night, a daylight-saving change, a sweep across a year.
5. **Automation state machine**, test-first with a fake clock and sender: every case in brief §10, plus on-by-hand schedule ticks, slider-while-off, dongle re-send, quit/sleep.
6. **Light model and wiring**: `KeyLightModel`, `CameraLive.onStreamingChanged`, app and delegate wiring. No UI yet.
7. **Panel design pass**: a short critique of the current panel against `DESIGN.md` and `PRODUCT.md`; build the new panel's views against preview data; render every state above with Xcode previews and show them to the user. **Checkpoint: the user signs off the look** before it replaces the old panel.
8. **Panel**: replace `MenuBarContent` with the signed-off design, wired to the real models. Check that the preview stops when the panel closes (if `onDisappear` doesn't fire for a `MenuBarExtra` window, detach on the window closing instead).
9. **Settings**: the Key Light section.
   - **Hardware checkpoint B (user, with me):** the unverified items in brief §5 and §8: order and gap of temperature then brightness on start, drag send rate, whether automation commands need sending twice, the 4 s grace on a preview-to-call handover, a single channel, light-off on quit and sleep. Tune the constants; one commit per fix.
10. **`DESIGN.md`**: the menu bar panel's layout, the retired Connected-Only Rule, the light controls and battery line.
11. **Phase end**: code-simplifier, `scripts/test-app.sh`, Debug and Release builds with no warnings, VoiceOver and contrast checks on the panel, confirm `git diff` touches nothing under `crates/`, write the Results section in `docs/plans/phase-8.md`.

Commits use the project's format (`feat(app): …`, `docs: …`) with no AI attribution. Current IOKit HID, SwiftUI and AppKit APIs are checked with Xcode's documentation search or Context7 rather than from memory.

## Verification

- Unit tests (`scripts/test-app.sh`): report builder, schedule, state machine (steps 2, 4, 5).
- Narrow build while iterating: `cd app && xcodebuild -project MXBar.xcodeproj -scheme MXBar -configuration Debug -derivedDataPath ../target/xcode build`.
- UI without hardware: Xcode previews, and the "MXBar (mock agent)" scheme with `scripts/run-mock-agent.sh` in a visible Terminal window.
- On hardware, with the user, after `scripts/install.sh` (the brief's done-when list):
  - the panel's switch and sliders drive the light; pulling the dongle makes the panel say so;
  - a call in any app lights the light at the scheduled temperature and saved brightness, ending it goes dark, and a handover from MXBar's preview to the call app doesn't blink;
  - with "Turn on with the camera" off, starting and stopping the camera (including opening the panel) never changes the light;
  - the temperature steps through an evening unnoticed on camera;
  - the main window is unchanged;
  - the user signs off the panel's look.

## Results

Built on 22 Dec 2026; hardware checks and sign-off pending. Nothing has been run on the real light yet.

Checks so far: `scripts/test-app.sh` (129 tests) and a Debug build with no Swift warnings. Nothing under `crates/`, the bridge or `scripts/` changed. The Release build happens at `scripts/install.sh`; it has not been run for this phase.

How it works:
- `KeyLightDriver` owns the dongle and one send queue; `KeyLightAutomation` holds the rules as a pure state machine; `SunSchedule` gives the Kelvin for a time and place; `KeyLightModel` joins them to the camera (`CameraLive.onStreamingChanged`), the clock and `UserDefaults` (`keyLight.*`).
- The panel (`MenuPanel`, 360 pt wide) shows the preview, the light controls, one warning line and the mouse batteries. `StatusItem` puts the panel's content in when it opens and takes it out when it closes, so the camera is let go.
- Settings has a Key Light section: day and evening temperature, location, channel.
- The test target compiles the app files named in its membership list in `project.pbxproj`; new testable files are added there.

Choices made while building:
- The automation defaults to on, and brightness to 50%.
- A camera stop while the light is off starts no grace period.
- Quit and sleep only darken a light the camera switched on, and only with the automation on.
- At launch, a light the camera had lit goes dark after 15 s unless the camera is streaming (covers a crash mid-call).
- On wake, MXBar feeds the camera's state back in, so a call still running is lit again.
- A command to the light cancels any slider value still waiting to be sent.
- The battery line shows any online mouse, including the MX Anywhere 3S, whatever the window lists.
- "Live" versus "In use by another app" is only read when the preview starts; there is no way to tell them apart later without touching the camera.

Known gaps:
- Xcode previews loop in `MXBar.xcodeproj`, because every build regenerates the bridge files. The panel renders came from a throwaway project under `target/`.
- The camera and mouse sliders still don't save a change made by keyboard or VoiceOver (older than this phase).
- A keyboard step on a light slider can be skipped if another command lands within 50 ms; the next change sends it.

### Right-click menu (added 22 Dec 2026)

A click on the menu bar icon opens the panel; a right click or Control-click opens a menu with Open MXBar, Settings… and Quit MXBar. The panel's footer is gone, and a More button beside the batteries opens the same menu.

Why AppKit: SwiftUI's `MenuBarExtra` can't tell a right click from a left one. `StatusItem` replaces it with an `NSStatusItem` and a borderless, non-activating `NSPanel`, the kind of window `MenuBarExtra` itself makes. An `NSPopover` would add an arrow and different chrome. The glass, the 16 pt corners, the place under the icon, the item's name (`Item-0`) and its removal behaviour are copied from `MenuBarExtra` as measured on macOS 27.3, so the icon should keep its place.

- On macOS 27 the panel opens and closes through `NSStatusItemExpandedInterfaceDelegate`, as `MenuBarExtra` does. On macOS 26 it uses the button's action.
- Every way of closing the panel ends in `StatusItem.close()`, which removes the content, so `LivePreview` detaches. `WhileOnScreen` is deleted.
- `WindowActions`, a `Commands` type, captures `openWindow` and `openSettings` at launch for `AppWindows`. Its command group is empty but must stay: SwiftUI never evaluates a type whose commands are `EmptyCommands`.
- `applicationShouldTerminateAfterLastWindowClosed` returns false. AppKit asks it each time the panel closes.

Checked with a throwaway app running the real `StatusItem` and `AppWindows` around stand-in content: the content appears and disappears once per opening for every scripted way of closing, and both windows open from the menu and the panel with no window open. Real clicks, the camera and MXBar itself were not run.

To check on hardware:
- left, right and Control-click on the icon, and a click on it while the panel is open;
- the Brio's light goes off each time the panel closes: click outside, Escape, the icon, another menu bar icon, More > Open MXBar and Settings;
- Open MXBar and Settings come to the front from the menu and from More, with the window closed;
- the panel's place on a second display, at the screen's edge and over a full-screen app;
- the icon after a login launch, in the same place as before, and the System Settings > Menu Bar switch and Tuck or Thaw still hiding it;
- the More button and the sliders from the keyboard and VoiceOver.

### Brightness Auto and the room sensor (added 22 Dec 2026)

Brightness gets an Auto mode like the temperature's, in place of the one remembered brightness. At night the user needs about 10%; in full daylight, 90 to 100%.

Decisions:
- Auto is the default, and the row reads "Auto · 10%". Moving the slider takes over until the light next goes dark, then Auto resumes; an Auto button returns to it sooner. Moving the slider while the light is off still switches it on.
- **Two switches in Settings turn it off**, because the sensor (an Aqara FP300) is sometimes unreliable. "Adjust brightness automatically" (on by default) off means one remembered level as before: no Auto on the row, no shortcut runs, no changes by the minute. It keeps the level the light last had. "Use the room sensor" (off by default) off means Auto follows only the time of day and the shortcut never runs; its name is kept.
- **The room sensor comes first**, when it's switched on and a shortcut is named. The user's HomeKit lux sensor sits above the light, facing the window, and reads the same (16 lux) with the light on or off, so the two can't chase each other. MXBar has no HomeKit code: it runs a shortcut the user made ("Room Lux"), which prints `15.999 lx`.
- MXBar runs the shortcut with `/usr/bin/shortcuts run` when the light comes on in Auto, then once a minute while it stays on in Auto. It never starts a run with the light off or its dongle unplugged. Runs start at least a minute apart, so a light switched off and on again uses the reading it has. A run is ended after 10 seconds and counts as failed. A sensor stuck on a believable value isn't detected; the switch and the slider are for that.
- The first number in the output is the reading, with a decimal point or comma; the unit is ignored. A lone comma or point with three digits after it counts as a thousands separator only where the Mac's region writes thousands that way, so 1,234 lx isn't read as 1.2.
- **Lux to brightness** runs through two points set in Settings, evenly by the logarithm of the lux, and holds their brightness outside them: 16 lux gives 10%, 500 lux gives 90%. The 16 is measured; the 500 is a guess, to be calibrated over a few weeks of calls. Whole percent, never below 1.
- **The time of day is the fallback**: without the sensor, after a failed run, and when the light comes on with no reading less than 5 minutes old. 10% from sunset to sunrise, up to 80% over the 2 hours after sunrise, and back down over the 2 hours before sunset. Sunrise and sunset are the temperature's, including the fixed 07:00 and 19:00. The day and night brightness are settings; the 2 hours aren't.
- **Gradual changes:** each minute the brightness moves at most 10 points towards Auto's value. It applies in full when the light comes on, when Auto is chosen again, when a setting changes, and at the first reading after a start from the time of day.
- A light that is already on is re-sent its last brightness, not a new one, when the dongle returns or a call starts.
- The panel's tooltip and VoiceOver value say whether the room sensor or the time of day sets the brightness. A failing sensor adds nothing else to the panel; Settings shows the last error under the shortcut's name.
- Saved state from before this change still loads, with the defaults above.
- The temperature works as before.

New files: `RoomSensor.swift` (pure: the settings, the curve, reading the output) and `ShortcutSensor.swift` (the `RoomSensorReading` protocol and the shortcut runner). The rest extends `SunSchedule`, `KeyLightAutomation`, `KeyLightModel` and the light's panel and Settings views.

Built on 22 Dec 2026: 187 tests pass and the Debug build succeeds. The panel and Settings were rendered with stand-in data. The Settings window is now a fixed 680 pt tall and scrolls. The shortcut has not been run from MXBar.

To check on the Mac:
- the shortcut run from inside MXBar, and any permission macOS asks for the first time;
- Auto through a day of calls, noting the time, the lux and the brightness wanted, to set the 500 lux point and the day brightness.

Still to check on hardware:
- A: whether macOS asks for Input Monitoring when the signed app opens the dongle (`MXBAR_LIGHT_CHECK=1` in a Debug run).
- B: temperature then brightness on start and the 50 ms gap; drag rate; whether commands need sending twice; the 4 s grace on a preview-to-call handover; a single channel; dark on quit and sleep, and lit again on wake; the camera's light going off each time the panel closes (click outside, click the icon, Open MXBar, Settings); arrow keys and VoiceOver on the light sliders.
- The panel's look over real video, for sign-off.
