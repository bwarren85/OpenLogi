# MXBar Phase 8 brief: key light + camera-first menu bar panel

Written 22 Dec 2026 in a separate session (`~/Developer/keylight`) where the light's protocol was reverse-engineered and tested on the real hardware. This is a **brief, not the agreed plan**: follow MXBar's normal workflow (plan mode first, save the agreed plan to `docs/plans/phase-8.md`, one commit per step, review checkpoint at the end). Everything needed is in this file; there is no need to read outside the MXBar folder.

Items marked **VERIFIED** were observed on the user's light. Items marked **UNVERIFIED** are read from the vendor app's code or are assumptions, and need a check on hardware.

---

## 1. What the user wants

1. **Control a Neewer GL25B key light from MXBar**, alongside the MX Brio controls.
2. **Automate the light from the webcam**: light comes on when the Brio starts streaming, goes dark when it stops.
3. **Colour temperature that follows the time of day**, like smart bulbs do. This replaces an earlier idea of tuning the light from camera image values, which the user rejected as "a never-ending fight between the two devices". Do not build any camera-feedback loop.
4. **Redesign the menu bar panel to be purely camera, preview and light.** In the user's words: a one-stop quick-access panel for "when I'm about to go into a call or if I'm already in a call and need to adjust", and "it needs to look aesthetic".
   - Remove the mouse rows. "We don't need an entry in there to tell me the mouse is connected — I already know this because I'm using it."
   - Keep the mice's **battery level only**, "so I know when it's about to die".
   - No camera controls in the panel. "I typically don't adjust anything besides the camera light once my position is set. If I set the FOV and it stays there, I shouldn't need to touch it — just the lighting."
   - A switch **in the panel** to turn the camera-driven light automation off and on.
5. **Nothing is added to the main MXBar window.** The light lives in the menu bar panel only. (Its few set-once options go in the Settings window; see §6.4.)

## 2. Scope changes this phase makes (get sign-off, then update the docs)

MXBar's rules currently forbid this work, so the phase starts by amending them:

- `CLAUDE.md` hard rule "Scope is the three devices in `PLAN.md`": add the Neewer GL25B (via the Neewer 2.4G USB dongle) as a fourth device, light control only.
- `PLAN.md`: add the device to the table, add Phase 8, add decisions-log entries (see §9). The non-goal "Litra lights" stays; this is a different light.
- `PRODUCT.md`: principle 1 says the menu bar answers "is everything connected and charged, and how do I look?". After this phase it answers only "how do I look?". Update the Users and Operating Context paragraphs to match.
- No upstream crate is touched and **the Rust bridge needs no change**. The light is pure Swift in `app/`.

## 3. The hardware

| | |
|---|---|
| Light | Neewer GL25B, bi-colour, 2900–7000 K |
| Link | Neewer 2.4 GHz USB dongle, plugged into the MacBook directly (not the KVM hub, as far as is known) |
| USB | Vendor `0x0581`, product `0x011D`, full-speed, no product name string |
| Class | HID, one interface. Primary usage page `0x01`, usage `0x10`. Report ID `0xBA`, 63-byte payload in each direction (64 bytes with the ID) |
| Direction | **One-way.** The light never reports state, and sends are not acknowledged |
| Vendor app | NEEWER Control Center 3.5.5 (Mac App Store, bundle `com.neewer.NeewerLiveProject`). Not needed once MXBar drives the light; both can run at once |

The vendor app also matches product `0x011E` (with usage `0x110`), a Bluetooth variant of the dongle. Only `0x011D` is in scope.

## 4. The protocol

Read from the vendor app's disassembly, then confirmed by driving the light.

### 4.1 RF command

```
77 <channel> <dataLen> <cmdID> <data…> <checksum>
```

- `channel`: `0x58` = all channels (the app's "All"). `1`–`10` = one channel. **`0` is wrong** and the light ignores it — this was the one bug found during testing.
- `dataLen`: number of data bytes.
- `checksum`: sum of every preceding byte, low 8 bits.

### 4.2 HID output report (64 bytes)

```
BA 70 <rfLen + 4> 00 00 00 00 <RF command…> <zero padding to 64 bytes>
```

- Sent with `IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0xBA, bytes, 64)`. Byte 0 of the buffer is the report ID.
- The four bytes after the length are left uninitialised by the vendor app (stack garbage, in both its arm64 and x86_64 builds). Zeros work. **VERIFIED**

### 4.3 Commands

| Action | cmdID | Data | Status |
|---|---|---|---|
| Brightness | `0x82` | 1 byte, 0–100 (%) | **VERIFIED** |
| Colour temperature | `0x83` | 1 byte, Kelvin ÷ 100, range 29–70 | **VERIFIED** |
| Power toggle | `0x85` | `01` | **VERIFIED** (works, but see §5) |
| Power on / off | `0x81` | `01` on, `02` off | **VERIFIED not to work**: the GL25B ignores it. The vendor app never sends it either |
| Combined CCT | `0x86` | brightness, Kelvin ÷ 100, green-magenta + 50 | **UNVERIFIED** on the GL25B; the app uses it for other light types. Don't use |

Colour temperature moves in 100 K steps: 42 values from 2900 K to 7000 K.

### 4.4 Test vectors (use these in unit tests)

First 13 bytes of the report, channel `0x58`; the remaining 51 bytes are zero.

| Command | Bytes |
|---|---|
| Brightness 10 % | `ba 70 0a 00 00 00 00 77 58 01 82 0a 5c` (this exact report dimmed the light) |
| Brightness 50 % | `ba 70 0a 00 00 00 00 77 58 01 82 32 84` |
| Brightness 0 % | `ba 70 0a 00 00 00 00 77 58 01 82 00 52` |
| 3200 K | `ba 70 0a 00 00 00 00 77 58 01 83 20 73` |
| 5500 K | `ba 70 0a 00 00 00 00 77 58 01 83 37 8a` |
| Toggle | `ba 70 0a 00 00 00 00 77 58 01 85 01 56` |

### 4.5 Reference implementation (working code from the test CLI)

```swift
import IOKit.hid

let allChannels: UInt8 = 0x58

func report(command: UInt8, data: [UInt8], channel: UInt8 = allChannels) -> [UInt8] {
    var rf: [UInt8] = [0x77, channel, UInt8(data.count), command] + data
    rf.append(rf.reduce(0, &+))
    let bytes: [UInt8] = [0xBA, 0x70, UInt8(rf.count + 4), 0, 0, 0, 0] + rf
    return bytes + [UInt8](repeating: 0, count: 64 - bytes.count)
}

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x0581, kIOHIDProductIDKey: 0x011D] as CFDictionary)
let device = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first   // nil: dongle absent
IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
let bytes = report(command: 0x82, data: [40])                                 // brightness 40 %
IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0xBA, bytes, bytes.count)
```

The CLI used a one-shot `IOHIDManagerCopyDevices`. MXBar should instead register matching and removal callbacks on the manager so the dongle can come and go.

## 5. How the light behaves (this shapes the design)

- **Brightness 0 % is fully dark. VERIFIED**
- **A brightness command wakes the light when it has been toggled off. VERIFIED** So "off" is really a standby in which the radio keeps listening.
- Therefore **MXBar never needs the power toggle**:
  - "On" = send the wanted brightness. Works whether the light was dark, toggled off or already on.
  - "Off" = send brightness 0. Works whatever state it was in.
  - Nothing can drift out of sync, which a toggle with no state read-back would.
- Leaving the light powered at 0 % around the clock is fine: the LEDs are unlit, and the electronics draw standby power in the "off" state too. The exact standby wattage is unknown.
- **UNVERIFIED**: whether a colour temperature command on its own also wakes the light; whether the light restores its previous brightness or needs one sent after waking; the minimum safe gap between two reports (the test CLI used 50 ms between chained commands, but chaining was only exercised before the channel fix, so treat it as untested); the maximum send rate during a slider drag.

## 6. What to build

### 6.1 Light driver (`app/MXBar/`, pure Swift)

- A small type that owns the `IOHIDManager`, tracks whether the dongle is present, builds reports (§4) and sends them.
- Sends run off the main actor on one serial queue, in order, the same pattern `CameraModel` uses for the camera.
- Slider drags: throttle to a sensible rate and always send the final value. Start around 20 a second and check on hardware.
- Sends are best-effort and unacknowledged. A failed `IOHIDDeviceSetReport` surfaces as a problem in the panel; a lost radio packet can't be detected. Consider sending automation commands twice a moment apart, and check on hardware whether that is needed.
- "Dongle present" is the only device state there is. Never show "light connected" or the light's current values as if they were read back: MXBar shows **what it last sent**.

### 6.2 Light state and automation

State MXBar keeps (in `UserDefaults`; **never** in the agent's TOML, which belongs to upstream types):

- `brightness` (1–100): the level to use when the light is on. Updated whenever the user moves the slider.
- `isOn`: whether MXBar last sent a non-zero brightness.
- `temperatureMode`: `.schedule` or `.manual(kelvin)`.
- Automation on/off, and the schedule's settings (§6.3).

Automation, driven by the existing `CameraLive.isStreaming`:

- **Camera starts streaming** (to any app): send colour temperature (schedule or manual), then the saved brightness.
- **Camera stops**: after a short grace period, send brightness 0. The grace period (start with about 4 s) stops the light blinking when the camera hands over from MXBar's preview to a call app, or when an app restarts its capture.
- **While streaming with the schedule active**: re-evaluate about once a minute and send only when the 100 K step changes.
- **Manual override**: moving the temperature slider switches to manual until the camera stops, then the schedule resumes. Moving the brightness slider just updates the saved brightness.
- **User turns the light off mid-call**: it stays off until the next camera start.
- **Automation switched off** (the panel's switch): camera starts and stops send nothing. Switching it off while the light is on leaves the light as it is; switching it on while the camera is already streaming applies the "camera starts" step straight away.
- **Light used outside calls**: the panel's switch and sliders work at any time. The automation's "dark on stop" only fires on a streaming → stopped transition.
- **Brio disconnects while streaming** (KVM switch away, unplug): treat as a stop.
- **MXBar quits or the Mac sleeps while the light is on because of the automation**: send brightness 0 if it can be done reliably; otherwise document that it stays on.
- Write this as a small state machine with an injectable clock and an injectable sender, so it is unit-testable without hardware.

Note that `CameraLive` counts MXBar's own preview as streaming. That is wanted here: opening the preview to check framing should light the user the way the call will.

### 6.3 Time-of-day colour temperature

- Two user-chosen values: **day** (default 5600 K) and **evening** (default 3200 K), both within 2900–7000 K.
- Sunrise and sunset are computed in Swift (the NOAA solar equations are enough) from a latitude and longitude the user enters once. No CoreLocation, so no Location permission prompt.
- Proposed curve: evening value overnight; from sunrise, blend to the day value over 60 minutes; hold; start blending back 60 minutes before sunset and reach the evening value at sunset. Round to the nearest 100 K.
- With no location entered, fall back to fixed clock times and say so in Settings.
- Handle polar edge cases without crashing (no sunrise or no sunset on a given day): hold the day or evening value.
- Pure function `(date, location, settings) → Kelvin`, unit-tested across a year including the solstices and a daylight-saving change.
- The clock is only a proxy for the room's light (overcast afternoons, closed blinds). The manual override covers that. An offset ("run 300 K warmer") is a possible later addition, not part of this phase.
- **Camera white balance is left alone.** The Brio stays on whatever the active profile says (normally auto). Locking it to the light's value is a possible later option if auto white balance hunts.

### 6.4 Settings window (not the main window)

A "Key Light" section with the set-once options. (The automation switch is **not** here: the user wants it in the panel, §6.5.)

- Day and evening temperatures, and the location for sun times.
- Channel: All (default) or 1–10. **UNVERIFIED**: only "All" was tested.

### 6.5 Menu bar panel redesign

Purpose: one place to get ready for a call and to adjust during one. Use Impeccable and `DESIGN.md`, as the workflow already requires for UI work; start with a critique of the current panel.

Remove:

- The mouse rows (`MouseRow`) as device entries: picture, name, transport badge, click-through to the mouse page.
- The field-of-view picker. It stays in the main window; the user sets it once.
- The "No devices connected" line as it stands, and the Brio row's device picture and name (the whole panel is the camera now).

Content, in rough priority order (the layout is for the design pass, not prescribed here):

1. **Live preview**, as the hero, **starting as soon as the panel opens** (decided; see §9). Reuse `CameraPreview` (its `attach()` / `detach()` already let more than one surface share it) and respect the existing rule about never changing the camera's format on MXBar's own initiative. A control to pop it out into the existing floating preview, with the shortcut shown.
2. **Camera status** in the honest-state style already used: live to MXBar, in use by another app, not connected.
3. **Key light**, the only adjustable thing in the panel:
   - an on/off switch, a brightness slider and a temperature slider;
   - a clear way to see and return to "following time of day" (showing the current scheduled value, e.g. "Auto · 4300 K");
   - a switch for **"turn on with the camera"** (the automation). Off means the light only ever changes when the user moves a control. Because the preview starts when the panel opens, this switch is also how the user stops the panel itself lighting the room.
4. **Mouse battery, and nothing else about the mice**: a compact battery reading for each connected mouse (the existing `BatteryMeter`), small and out of the way, made obvious when a battery is low. No pictures, names beyond what's needed to tell two mice apart, transport badges or click-through.
5. **A minimal footer**: Open MXBar, Settings, Quit.

Not in the panel: zoom, exposure, white balance, field of view or any other camera control. Whether the **camera profile chips** stay is not settled (open question 1).

States to design:

- Brio not connected (KVM switched away): no preview; the light controls still work.
- Dongle not plugged in: light section says so and offers nothing else.
- Camera permission not granted.
- Camera in use by another app (the preview still works; that is today's behaviour).
- Agent or permission problems: the camera and the light don't depend on the agent, so these no longer deserve full cards here. Suggest one compact warning line that opens the main window, whose home page already shows the full notices (`PermissionNoticeView`, `ApprovalNotice`, `AgentSetupNoticeView` are shared with it).

Constraints:

- `.menuBarExtraStyle(.window)` closes on a click outside. Fine for a quick adjustment; the floating preview is the thing that stays up.
- Deployment target is macOS 26; the user's Mac runs macOS 27.
- Native controls, light motion only, per `PRODUCT.md`.

## 7. Open questions for the user (ask in plan mode)

1. **Do the camera profile chips stay in the panel?** The user said no camera controls are needed there and named field of view; profiles weren't mentioned either way. Recommended: remove them too, unless the user switches profiles before calls.
2. **Brightness: one remembered level, or one per camera profile?** Recommended: one level. (An earlier conversation floated "brightness comes from the camera profile"; that needs extra storage kept in step with profile renames and deletes, for little gain.)
3. **Should the light go dark when the KVM switches away mid-call?** §6.2 says yes, because MXBar can no longer tell whether the camera is in use. Calls taken on the other computer get no automation either way.
4. **Blend length and defaults** for the schedule (60 minutes, 5600 K / 3200 K).
5. **What counts as a low mouse battery** (suggest 15 %), and whether the battery reading shows always or only when low. Recommended: always, small; emphasised when low.

## 8. Risks and things to check on hardware

| Risk | Check or mitigation |
|---|---|
| macOS asks for Input Monitoring before MXBar can open the dongle. The test CLI ran from a terminal with no prompt, but the device's report fields use the keyboard usage page | Test early in the built, signed app. If a prompt appears, stop and discuss: MXBar itself has no Input Monitoring grant today (the agent helper does) |
| Lost radio packets leave the light in the wrong state | Optional double send; every slider move re-sends anyway; the next camera start corrects it |
| Light blinks on camera handover between apps | Grace period on stop (§6.2); tune on hardware |
| Opening the panel lights the room unexpectedly | Accepted by the user; the panel's "turn on with the camera" switch turns it off |
| Dongle moves to the KVM hub later | The hot-plug handling in §6.1 already covers reconnects |
| App Sandbox | MXBar is not sandboxed today (no entitlements file). If that ever changes, HID access needs `com.apple.security.device.usb` |
| Send rate during drags | Unknown limit; start at about 20 a second |

## 9. Decisions already made (for the decisions log)

- Key light control and automation are built into MXBar, not a separate app.
- Time-of-day colour temperature, not camera-feedback tuning.
- Power is brightness 0 / brightness N. The toggle command (`0x85`) and the on/off command (`0x81`) are not used.
- The menu bar panel is preview and light, plus mouse battery levels. No mouse device rows, and no camera controls (no zoom, no field of view).
- The preview starts as soon as the panel opens, even though that turns on the Brio's LED and, with the automation on, the key light.
- The automation has an on/off switch in the panel itself.
- No additions to the main window; set-once options go in Settings.
- Location for sun times is typed in, not read from Location Services.

## 10. Tests and done-when

Unit tests (`scripts/test-app.sh`):

- Report builder against the vectors in §4.4, including the checksum and the 64-byte length.
- Schedule function: midday, midnight, both blends, rounding to 100 K, no location, polar days, a daylight-saving change.
- Automation state machine with a fake clock and sender: automation switched off (nothing is sent on start or stop, including when it is switched off mid-stream), start, stop with grace period, handover inside the grace period, manual override and its reset, minute ticks that only send on a step change, Brio disconnect.

**Done when:**

- With the dongle plugged in, the panel's switch and sliders drive the light, and the panel says so plainly when the dongle is missing.
- Starting a call in any app lights the light at the scheduled temperature and saved brightness; ending it makes the light go dark; a handover from MXBar's preview to a call app doesn't blink.
- The temperature follows the time of day across an evening, in steps too small to notice on camera.
- The menu bar panel shows the live preview and the light controls, with the mice reduced to their battery levels, and the user signs off the look.
- With "turn on with the camera" switched off in the panel, starting and stopping the camera (including by opening the panel) never changes the light.
- The main window is unchanged.
- `CLAUDE.md`, `PLAN.md` and `PRODUCT.md` describe the new scope.
