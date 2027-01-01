# Phase 11 plan: clear the picture

Agreed 1 Jan 2027. The first of three phases that build the "First light" redesign (`docs/emmex-redesign/`): this one is the menu bar panel. Phase 12 is the MX Brio page's inspector and Phase 13 the mouse page's button map; each gets its own plan when it starts.

## Context

The panel answers "how do I look?", but it draws its status and its Pop Out button over the picture, says nothing while the camera starts, and gives no sign of how long a light level set by hand lasts. This phase leaves the picture clear, puts one status row under it, and gives both sliders a fixed place for Auto and one line saying how long the levels hold.

Views only. The status item, the panel's window and placement, the camera session, the light's model, automation and transport are not touched. Nothing under `crates/` changes.

## Where the branch stands

`feat/emmex-redesign` is `master` (`f5688782`) with the two redesign document commits cherry-picked onto it. The proposal branch sits on history from before the 1 Jan 2027 upstream sync, so it wasn't merged. Since the proposal's baseline (`31a51d00`) only the bridge changed; no Swift in `app/` did.

Baseline before any change: `scripts/test-app.sh`, 277 tests in 32 suites, all passing.

## Decisions (1 Jan 2027)

The owner's:

- **Review build:** at the checkpoint, once the build and tests pass, `scripts/install.sh` runs from this branch and replaces the installed Emmex. Going back is the same script from `master`.
- **Sliders:** the capsule sliders keep today's drawing (the sun inside the white fill, the round knob holding a thermometer). The mockup's symbols beside the names and its thin bar thumb aren't built.

My calls (say if any is wrong):

- The status row's text is 12 pt in from the panel's edge, in line with "Key Light" and the battery line, as `DESIGN.md` has everything outside a card. The redesign says 8 pt; only the Pop Out button sits that far in.
- The value beside a slider is primary text and the word "Auto" secondary, as the mockup draws them. On the Lighting card, which is glass, both are primary.
- No scrolling fallback for a short display unless the panel is seen not to fit one. Its height is measured and recorded in Results.
- The line under the sliders comes and goes. If the panel growing by a line under a drag is seen to disturb it, the line's height is reserved while the light's dongle is in.

## What the status row says

| Camera | Preview | Row |
|---|---|---|
| First scan not finished | any | No row. "Looking for the MX Brio…" as now |
| Not connected | any | No row. "MX Brio isn't connected" as now |
| Connected | Needs access, denied, unavailable, failed | No row: the preview's own message and button, with nothing over or under it |
| Connected | Idle or starting | "Starting camera…", no dot; Pop Out |
| Connected | Idle, and Emmex has no Camera access | No row: the preview is about to say so (added in review, see Results) |
| Connected | Running, another app had the camera when it started | Red dot, "In use by another app"; Pop Out |
| Connected | Running, the camera counted as streaming | Red dot, "Live"; Pop Out |
| Connected | Running, not yet counted as streaming | Nothing at the leading side, its place kept; Pop Out |

While the panel fades out it keeps showing what it last showed: the camera is let go as it closes, which would otherwise read as starting (added in review).

The red dot goes with a stream, never with the blurred loading picture alone. The row is at least 36 pt tall, in callout. Pop Out shows its shortcut if there's room, then its name alone, then its symbol alone (still named for VoiceOver); the status is never the one to give way. It reads "Put Back" while the floating preview is up.

## What the light's card says

- Each slider's row: its name, then a fixed place holding the word "Auto" or a "Use Auto" button, then the value alone ("68%", "4600 K"). The place is as tall and wide as the button either way, so nothing moves when it changes. "Use Auto" returns only its own level to Auto.
- Help on a value says it's what Emmex sends, since the light doesn't report back.
- One line under both sliders, the first of these that applies:
  1. the Keep offer or its receipt, when the model has one (wording, whole-night behaviour and Undo unchanged);
  2. "Levels for next time", while the light is off;
  3. "Manual until the light turns off", while either level is set by hand;
  4. nothing.
- A change the dongle refused keeps its own line above that one, and is never replaced by it.
- The sliders stay usable while the light is off.

## Steps

One commit each.

1. **`PanelCamera` as a tested value.** Move it to `PanelCamera.swift` with the table above as a pure function of whether the camera was found, the preview's phase, whether it shares the camera and whether the camera counts as streaming. `.picture(status: String?)` becomes `.picture(PictureStatus)`: `.starting`, `.live`, `.shared`, `.quiet`. `PanelCameraTests` covers every row. Added to the test target's `membershipExceptions` in `project.pbxproj` by hand.
2. **The status row** in `MenuPanel.swift`, replacing the capsules over the picture. The video stays one branch and the first child of its stack, so `LivePreview` is never rebuilt as the row comes and goes.
3. **The slider rows** in `KeyLightSection.swift`: the fixed Auto place and the value on its own.
4. **The line under the sliders**, chosen by `KeyLightNote` (pure, in `KeyLightNote.swift`, with `KeyLightNoteTests`). Primary text where the levels sit on glass.
5. **Previews** in `MenuPanelPreviews.swift`: starting, running with no label yet, a long shortcut, a refused change with a Keep offer, no mouse, two mice, a warning, light appearance.
6. **Checks:** `scripts/test-app.sh`; `check_glass.py app/MXBar --target 27.0`; the VoiceOver, contrast and Dynamic Type skills over the changed views; code-simplifier; a fresh review of the phase's diff. Each fix its own commit.
7. **Docs:** this phase's changes in `DESIGN.md`, Phases 11 to 13 in `PLAN.md`, Results below.
8. **Install** from the branch and stop for the owner's review.

Reused as they are: `PopOut`, `KeepLine`'s wording and Undo, `KeyLightProblem`, `CapsuleSlider` with its drag, adjust and commit, `WarningLine`, `MouseBatteries`, `MoreMenu`.

## Where this differs from DESIGN.md

- **Panel Picture:** nothing is drawn over the picture. The status and Pop Out move to a row under it, and starting is said in words.
- **Key Light Card:** "Auto · 42%" becomes the word "Auto" and the value "42%" apart; the small "Auto" button becomes "Use Auto" in a place that's always there; a line under the sliders says how long the levels last.
- **Layout › Menu bar panel:** the order gains the status row, and the panel is about a row taller.

## For the owner's review

The redesign's one question for this phase: does a clear picture earn the extra row, at the desk? Steps 2 and 3–4 are separate commits, so the row can be taken back and the light's changes kept.

To try: open the panel twice and watch it say "Starting camera…" then "Live"; join a call first and open it ("In use by another app"); Pop Out and Put Back, and the shortcut; move the brightness only, then Use Auto; switch the light off and move the temperature, then the brightness; hold a level 10 seconds off the curve, Keep, Undo; the Lighting card on the MX Brio page, which shares the levels; the KVM switched away.

## Results

Built 1 Jan 2027 on `feat/emmex-redesign`. Nothing under `crates/` changed, and `StatusItem`, `PanelPlacement`, `CameraPreview`, `KeyLightModel`, the automation and the driver are as they were.

### Commits

| Commit | What |
|---|---|
| `c6e894f7` | `PanelCamera` in its own file, with the table as a tested rule |
| `b3f657c7` | The panel's states side by side in a Debug window; the previews as one list |
| `0dc41e42` | The status row under the picture |
| `f9fed4d3` | The fixed place for "Auto" and Use Auto; the value apart |
| `ca349934` | The line under the sliders, chosen by `KeyLightNote` |
| `10f07d54` | code-simplifier's three edits |
| `92298f00` | Tooltip wording: "What Emmex sends", and help of its own for "Auto" |
| `08d21081` | The shortcut in Pop Out's help |
| `6f5cae74` | Review fix: the row steady as the panel opens and closes |
| `e0b3a8f4` | A test for the model's Keep line |

Reverting `0dc41e42` and `6f5cae74` together takes the row back and leaves the light's changes.

### Checks

- `scripts/test-app.sh`: 295 tests in 35 suites pass (277 in 32 before). New: `PanelCameraTests`, `KeyLightNoteTests`, `KeyLightModelNoteTests`.
- Debug build of the MXBar scheme: succeeds, no new warnings.
- `check_glass.py --target 27.0`: no errors or warnings in any file this phase touched. Run over the whole folder it stops with an error of its own on `StatusItem.swift` and `WindowBanner.swift`, which this phase didn't change; every other file is clean.
- code-simplifier: three small edits, taken.
- Independent review of the diff: one real fault, fixed in `6f5cae74`. As a panel fades out it lets the camera go, and the new row then said "Starting camera…" for the length of the fade; and without Camera access a row came and went as the panel opened and closed, changing its height by 36 pt. Also from the review: the test in `e0b3a8f4`. Left as the plan has it: a Keep receipt stays on the line until the panel closes even if a level is then nudged by hand (Use Auto shows beside it; putting the hint first would hide Undo).
- Accessibility skills over the changed views. VoiceOver: labels, traits and hidden elements pass; each Use Auto button names its level; the hidden button can't be reached. Text size: nothing fixed that would clip. Contrast: see below.

### How it was looked at

Xcode's preview rendering timed out twice on this Mac, as it did in Phase 10. So a Debug build now opens one visible window of the panel's states when `MXBAR_GALLERY` names them (by the letter their names start with, or `all`), with stand-in video and a light that sends nothing. Every state in `PanelExample` was looked at that way, dark and light. The captures weren't kept.

The real panel was opened twice for ten seconds in the Debug copy, which has no Camera access, so neither the camera nor the light came on: the preview's message with no row, "Levels for next time" under a light that's off, and a height that held from open to close.

Sizes: the panel is about 455 pt tall in Auto (about 420 before), about 485 with the line under the sliders, and about 520 with a refused change above a Keep offer. That fits every display in use, so no scrolling was built and `PanelPlacement` wasn't touched.

### Differences from the plan

- The Debug states window (`b3f657c7`) wasn't planned.
- `CapsuleSliderRow` now takes whatever goes at its trailing side, and `SliderValue` draws the figures, in place of a value string and a style.
- Both values are given the width of "7000 K", so "Auto" sits in one column.
- The row is 30 pt with 6 pt above it, 36 pt in all, which evens the space either side of the Pop Out button.
- Pop Out's help carries the shortcut.

### Contrast, for the owner to judge

The panel's quiet text is `.secondary`, as `DESIGN.md` has it for the panel's status lines and percentages. Measured on a capture of the real panel (dark appearance, over a dark desktop), "Auto", the line under the sliders and the battery percentage are about 3.5 : 1; on the stand-in background in light appearance about 3.9 : 1. Primary text is 12 : 1. Small text is usually held to 4.5 : 1. The battery line has always been so; "Auto" and the line under the sliders are new. Making the light card's quiet text primary in the panel, as it already is on the glass Lighting card, is one argument (`isOnGlass: true` in `KeyLightSection`). Not changed, since the redesign draws "Auto" quiet.

### Not checked

- The real panel with the camera running: "Starting camera…" turning to "Live", "In use by another app" during a call, and how long the panel takes to open. The Debug copy has no Camera access and the installed app wasn't driven.
- The panel growing by a line the moment a slider is first moved by hand, under a real drag.
- Pop Out as a symbol alone: nothing real is long enough to force it. Dropping the shortcut was seen, with a made-up one.
- VoiceOver, the keyboard, Increase Contrast, Reduce Transparency and Reduce Motion, live. A second display and the rightmost menu bar position.
- The real light: nothing was sent to it.

### Signed off, with checks still to do

The owner signed the phase off on 1 Jan 2027 from the Debug states window, away from the desk: no MX Brio, no dongle, no KVM. Nothing below has been seen on the real camera or light yet. The owner means to go through it on the morning of 2 Jan 2027, in the installed Emmex, which is this branch's build (open it from Applications first: it wasn't running when the phase was signed off).

At the desk:

- [ ] Open the panel twice: "Starting camera…", then the red dot and "Live", with nothing over the picture, and the panel the same height throughout.
- [ ] Open it during a call: "In use by another app".
- [ ] Pop Out and Put Back, from the button and the shortcut.
- [ ] Close the panel while it's live: the row keeps saying "Live" as it fades, never "Starting camera…".
- [ ] Move the brightness only: Use Auto appears beside it alone, and the line says "Manual until the light turns off". Does the panel growing by that line, under the drag, feel right? Use Auto puts it back.
- [ ] Switch the light off and move the temperature: "Levels for next time", and the light stays off. Then the brightness: it comes on.
- [ ] Hold a level well off the curve for 10 seconds: Keep, then Undo, with the real light following.
- [ ] The Lighting card on the MX Brio page, which shares these rows.
- [ ] The KVM switched away, and back.
- [ ] How long the panel takes to open, against how it felt before.

From `docs/emmex-redesign/CHECKS.md`, not yet done live by anyone:

- [ ] Light appearance, a non-blue accent, Increase Contrast, Reduce Transparency, Reduce Motion.
- [ ] Keyboard only, and VoiceOver.
- [ ] A second display, and the icon at the right-hand end of the menu bar.

Still to decide:

- [ ] At the desk, does a clear picture earn the extra row? Reverting `0dc41e42` and `6f5cae74` takes it back.
- [ ] "Auto" and the line under the sliders: quiet, as the redesign draws them, or primary so they read more easily (see Contrast above)?

Anything these turn up is fixed on this branch before the redesign is merged, whichever phase is under way by then.
