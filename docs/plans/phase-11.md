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
| Connected | Running, another app had the camera when it started | Red dot, "In use by another app"; Pop Out |
| Connected | Running, the camera counted as streaming | Red dot, "Live"; Pop Out |
| Connected | Running, not yet counted as streaming | Nothing at the leading side, its place kept; Pop Out |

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

To be written when the phase is built.
