# Phase 9 plan: the light belongs to the camera, and a round of polish

Agreed 22 Dec 2026. Mockups the owner chose from are in `phase-9-mockups/` (untracked; not to be committed).

## Context

Phase 8 added the key light as a fourth device and gave it half the menu bar panel and its own Settings section. The owner's review: the app works but feels "B grade", and MXBar is drifting from an MX-device app into a controller for several products. The agreed reframing is that the light is not a device MXBar manages; it is how the MX Brio's picture is lit. From that, and from the mockup review on 22 Dec 2026, this phase:

- moves the light's set-once options out of Settings into a **Lighting** section on the camera page, built around a curve through the day;
- makes the light **learn** from overrides, replacing weeks of hand-kept notes;
- redraws the panel's light controls, the menu bar icon, the floating preview and the mouse page's wording.

Phase 8's remaining hardware checks (a real call, sleep and wake, quit with the light on) are still open and carry into this phase's review.

## Decisions (22 Dec 2026)

- **Panel:** option A. The Key Light card keeps its title and switch, gets thick capsule sliders (white brightness fill with a sun glyph; warm-to-cool gradient for temperature), and loses "Turn on with the camera".
- **Switching the light off by hand** holds until the camera next stops (today's behaviour, unchanged). The owner switches it back on if they go straight from the panel into a call.
- **Lighting section** on the camera page: "Turn on with the camera" (default on), one combined chart (height is brightness, fill colour is temperature, smooth curve, no explanatory key), the selected point's editor with the same capsules, location, channel.
- **Points are anchored to the sun** (an offset from sunrise or sunset), so the curve moves with the seasons.
- **Location by city search.** No typed coordinates, no Location permission. The search text goes to Apple's Maps service.
- **"Adjust brightness automatically" is removed.** The curve always drives Auto; the panel sliders still override until the light next goes dark.
- **Learning prompt:** version 1 from the mockups, one quiet line at the bottom of the card with a Keep button.
- **Menu bar icon:** treatment 1 (ring fills when the light is on, red centre when the camera is live, mouse mark drains to a red sliver when a battery is low), at a fixed width.
- **Floating preview** stays MXBar's own window (so it stays hidden from screen sharing) and takes on the system picture-in-picture feel: drag from anywhere, glass buttons, matching corner radius, smooth aspect-locked resize, snapping to the four corners.
- **Mouse page:** cards named "Pointer", "Scrolling", "Wheel & Panel", "Advanced"; "Thumb wheel speed" keeps its name. Tracking speed stays in DPI and its value becomes typeable. Pointer speed shows only on a mouse with no DPI control.
- **Home page stays.** No sidebar.
- One phase, reviewed at the end. Opus agents build; one commit per step.

My calls (say if any is wrong):

- A curve holds 2 to 8 points. The default is built from the owner's current settings: night values at sunrise and sunset, day values 2 hours after sunrise and 2 hours before sunset.
- Temperature and brightness share the same points, so the temperature's separate one-hour blend goes.
- The Keep offer appears when a hand-set value has been steady for 10 seconds and differs from the curve by 5 points of brightness or 200 K. Keep moves the nearest point if one is within 45 minutes, otherwise adds a point at the current time; at 8 points it replaces the nearest. The line then reads "Kept" with Undo until the panel closes, and the row returns to Auto.
- A selected point on the chart shows its values beside it.
- Mouse rows show a spinner only when a write takes longer than 0.3 s.
- The Settings window returns to its earlier size, since the Key Light section leaves it.

## Design

### Lighting model (pure, tested first)

| File in `app/MXBar/` | Change |
|---|---|
| `LightCurve.swift` (new) | Points `{anchor: sunrise or sunset, offsetMinutes, brightness, kelvin}`; `values(at:sun:) -> (brightness, kelvin)` by monotone cubic interpolation over the day, wrapping at midnight; `keeping(brightness:kelvin:at:sun:)` for the learning rule; default and migration from `SunSchedule`'s four values. |
| `SunSchedule.swift` | Keeps the NOAA sun times and fixed 07:00/19:00 fallback; `kelvin(at:)` and `brightness(at:)` read the curve. Location gains a place name. Old stored data still decodes. |
| `KeyLightAutomation.swift` | Drops `adjustsBrightness`. Adds the "offer to keep" state as a pure decision (inputs: mode, hand-set values, curve values, time steady). |
| `KeyLightModel.swift` | Stores the curve in `UserDefaults` (`keyLight.curve`), migrates once, exposes the offer, `keep()` and `undoKeep()`. |
| `PlaceSearch.swift` (new) | City search behind a small protocol (MapKit's local search completer; check the current API in the docs before writing). Returns name, latitude, longitude. |

### Views

| File | Change |
|---|---|
| `DesignKit.swift` | `CapsuleSlider`: the thick slider with a glyph and an optional gradient, adjustable by keyboard and VoiceOver, with the same drag, commit and step callbacks `SliderRow` has. One shared temperature gradient. |
| `KeyLightSection.swift` | Option A card; the Keep line; no camera switch. |
| `LightingCard.swift`, `LightCurveChart.swift` (new) | The Lighting section and its chart: draggable points, add and delete, sunrise and sunset marks, the now marker, the selected point's editor. Every point is also reachable and editable from the keyboard and VoiceOver. |
| `CameraPanelView.swift` | Lighting card added to the controls column, shown whether or not the dongle is plugged in (with a quiet "dongle not plugged in" line). |
| `SettingsView.swift`, `KeyLightSettings.swift`, `LocationEntry.swift` | Key Light section, lat/long entry and their tests removed; window back to its earlier size. |
| `StatusItem.swift` (`MenuBarIcon`) | Draws the five states at one fixed size, following the menu bar's light or dark appearance, and redraws when camera, light or battery state changes. Same autosave name. |
| `StatusItem.swift`, `CameraPreviewView.swift` | Panel fades and scales in and out (about 0.15 s, off under Reduce Motion). The preview's black box with a spinner is replaced by a soft placeholder that cross-fades to the picture. A blurred last frame is used only if it can be had without processing every frame; otherwise the placeholder stands. |
| `FloatingPreview.swift` | Borderless rounded panel; drag from anywhere on the video; glass hover buttons (mirror, grid, close); aspect-locked resize; on release, spring to the nearest corner, with a flick choosing the corner. Inset, radius and spring are matched by eye against Safari's picture-in-picture window with the owner. Still hidden from screen capture. |
| `MousePanelView.swift` | The four cards as decided; "Scroll wheel" becomes one three-way choice (Clicks, Smart, Spins) over the existing ratchet and SmartShift flags; "Flick speed to spin", "Click strength", "Thumb panel firmness", "Finer scroll steps"; typeable DPI. The per-app scrolling card uses the same words. No setting is lost. |

Not touched: anything under `crates/`, the bridge, `scripts/`, the home page, the camera's own controls, the button map.

## Steps, one commit each

Before step 1: save this plan as `docs/plans/phase-9.md` and commit it.

1. **Docs.** `CLAUDE.md`, `PLAN.md`, `PRODUCT.md`: three MX devices, and a key light that belongs to the camera; Phase 9 and these decisions in the log. `DESIGN.md` is updated at step 12.
2. **Light curve**, test-first: interpolation (no overshoot, flat overnight, wrap at midnight), sun anchoring across seasons and the fixed-time fallback, polar day and night, the 2 to 8 point limits, migration from today's four values.
3. **Learning rule**, test-first: when the offer appears and goes, move versus add versus replace, undo.
4. **Model wiring**: curve storage and migration, automation follows the curve, the "Adjust brightness automatically" switch removed, old saved data still decodes.
5. **City search** and the place name on the schedule.
6. **Capsule slider** in `DesignKit`, then the panel's Key Light card with the Keep line.
7. **Lighting card and chart** on the camera page; Key Light leaves Settings.
8. **Menu bar icon** states.
9. **Panel motion** and the preview placeholder.
10. **Floating preview** restyle, dragging, resize and snapping.
11. **Mouse page** wording, cards and typeable DPI.
12. **`DESIGN.md`**: the reframing, the capsule slider and gradient as stated exceptions to "native controls only" and "colour for state only", the icon states, the Lighting section, the floating preview.
13. **Phase end**: code-simplifier, `scripts/test-app.sh`, a Debug build with no Swift warnings, a check that `git diff` touches nothing under `crates/` or `scripts/`, `scripts/install.sh`, and a Results section in `docs/plans/phase-9.md`.

Commits use the project's format with no AI attribution. Nothing is pushed.

## Verification

- **Tests** (`scripts/test-app.sh`): curve, learning rule, model migration, place search parsing, and the existing suites.
- **Build**: Debug through the Xcode tools while iterating; Release through `scripts/install.sh` at the end.
- **Renders**: the panel card, Lighting card and mouse page rendered off screen with fake data and compared with the chosen mockups before install.
- **With the owner, after install:**
  - the panel card matches option A; overriding Auto brings the Keep line, Keep changes the curve, Undo restores it;
  - the chart's points drag, add and delete; the light follows the drawn curve; the city search finds the owner's city and the sunrise and sunset marks are right;
  - Settings has no Key Light section and existing brightness and temperature settings survived as the default curve;
  - the icon shows each state without moving its neighbours, and Tuck still manages it after logging out and in;
  - the floating preview drags from anywhere, snaps to all four corners on each display, resizes smoothly and stays out of a screen share;
  - both mice: every former setting is still reachable, typing 1100 sets 1100 DPI;
  - the open Phase 8 checks: a real call, sleep and wake, quitting with the light on.

## Results

Built on 22 and 23 Dec 2026; install, hardware checks and sign-off pending. Nothing has been run on the real light, mice or camera yet.

Checks so far: `scripts/test-app.sh` (224 tests) and a Debug build with every Swift file recompiled and no Swift warnings. Nothing under `crates/`, the bridge or `scripts/` changed. The Release build happens at `scripts/install.sh`; it has not been run for this phase.

| Step | What was built | Commit |
|---|---|---|
| 1 | The plan, then `CLAUDE.md`, `PLAN.md` and `PRODUCT.md`: three MX devices, and a light that belongs to the camera | `efbeac09`, `31f1ce4c` |
| 2 | `LightCurve`: 2 to 8 points anchored to the sun, joined by a smooth curve that never overshoots | `443389f8` |
| 3 | When to offer to keep a level set by hand, and how keeping it changes the curve | `7ac6d941` |
| 4 | `KeyLightModel` stores and follows the curve, migrates the four old values once, and keeps and undoes | `51266e03` |
| 5 | `PlaceSearch`: cities from Apple Maps | `6b826cbc` |
| 6 | `CapsuleSlider`, the panel's Key Light card and the Keep line | `087d7e94` |
| 7 | The Lighting card and its chart on the camera page; Key Light leaves Settings | `f798f297` |
| 8 | The menu bar icon's states, drawn in code | `caec036d` |
| 9 | The panel's fade, and the preview's placeholder | `c4c09c19` |
| 10 | The floating preview: borderless, dragged from anywhere, glass buttons, springs to a corner | `a40e4806` |
| 11 | The mouse page's cards and wording, one wheel choice, a DPI that can be typed | `6f280687` |
| 13 | Fixes and the simplification pass | `3d814dd3`, `d165f719`, `918866fd`, `f8649d22` |

Step 12 is the commit that updates `DESIGN.md`, just before this section's.

What the last four commits did:
- The Keep, Undo and Auto buttons' actions say they belong to the main actor. Two concurrency warnings were reported there.
- The chart's value tag picks a side that is free of the other points (`ChartTagPlacement`), and off the curve's line where it can.
- Code the light's own sliders had replaced is gone.
- A slider or a point dragged away and back to the exact spot it started from is now saved, and Cancel in the city search stops a city that is still being looked up from being set.

Differences from the plan, and choices made while building:
- Where the sun doesn't rise or doesn't set that day, the curve uses the fixed 7:00 and 19:00. The card says so.
- Keep takes everything set by hand together, so what's kept is what's on the light, even if only one value is far from the curve.
- Keeping a value at night added a point there, so the night was no longer flat. Changed after review, below.
- Undo puts the curve back but leaves the light as it was set by hand. The same value isn't offered again until something else is set.
- After Keep the line reads "Your 2 pm is now 90%", with Undo, not just "Kept".
- City results show the region under the name, not the sun's times. The times show once a city is picked.
- The placeholder stands in for the picture; there is no blurred last frame, which would mean processing every frame.
- The menu bar item keeps its variable length. Its image is 18 pt in every state, which is what keeps its neighbours still.
- "Snap to screen corners" is on unless it was switched off before, and a drop always goes to a corner. It used to be off, and to snap only near one.
- The chart's points move in 5-minute steps from sunrise or sunset, and stay at least 15 minutes apart.

Known gaps:
- Pointer speed has no control on a mouse with a DPI, as decided. One set there before this phase still applies and can't be seen or changed in MXBar.
- The camera and mouse sliders still don't save a change made by keyboard or VoiceOver (older than this phase). The light's do.

Still to check on screen and hardware:
- Icon: each state, on a light and a dark menu bar; its neighbours don't move; Tuck still manages it after logging out and in.
- Panel: the fade in and out, and the Brio's light going off promptly each time it closes.
- Floating preview: resizing from every edge of a borderless window; dragging, including from a button; a flick; snapping on each display; staying out of a screen share. Its inset, radius and spring against Safari's.
- Light: the owner's saved brightness, temperature and location came across as the default curve; the light follows the drawn curve; Keep and Undo; the city search and its sunrise and sunset; dragging, adding and deleting points.
- Mice: typing 1100 sets 1100 DPI; Clicks, Smart and Spins on the real wheel; every former setting is still reachable, apart from pointer speed as above.
- VoiceOver and the keyboard on everything new: the capsule sliders, the chart's points, the Keep line, the city search, the typed DPI, the Advanced card and the floating preview's actions.
- Open from Phase 8: a real call, sleep and wake, and quitting with the light on.

### After review (23 Dec 2026)

The owner tried the installed build. The floating preview, the menu bar icon, the mouse page and having no blurred last frame were all signed off. These changes followed; `scripts/test-app.sh` passes with 249 tests.

| What changed | Commit |
|---|---|
| A point on the light curve can be deselected, and none is selected at first | `9ed9c3ae` |
| Undo and redo for the curve, and the Delete key deletes a point | `85e06181`, `584df710` |
| Reset Curve… | `d5e7717e` |
| The city search picks only from results for the text as it is; older ones stay up dimmed | `1a578faf` |
| The Brio's page opens without the camera, with a notice and the Lighting card | `1b7c2341` |
| Keep after dark moves the whole of a level night instead of adding a point | `0f571713` |

How Keep works at night:
- The night is the stretch over midnight, from the day's last point to its first. It's level when both have the same brightness and temperature.
- With the sun down and one of those points within 45 minutes, that point also moves to the current time, so the light doesn't change and the night stays level.
- Before sunset the older rule still applies. A Keep in the last 45 minutes of the day can therefore move the night's first point and leave the night uneven.
- A curve of two points at one level has no separate day, so a Keep at night changes all of it.

Still to check: the new page and the dimmed city results on screen, and a KVM switch while the page is open. None of it has been rendered. The off-screen render script, `target/panel-preview/Real/build.sh`, puts real windows on the screen (`Seats.swift` and `Float.swift`), so it was left alone; fix that before it's used again.
