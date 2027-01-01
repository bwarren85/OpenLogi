# Phase 14.1: final corrective pass

Started 2 Jan 2027, from `785cbe78`, after an independent review of Phase 14. Swift app, tests and documents only. No redesign, nothing under `crates/`, no merge, no install.

## The findings, checked against the code

| # | Finding | Verdict |
|---|---|---|
| A | The camera can become busy between "is it free?" and the format being set | **Confirmed.** `CameraPreview.run` asked once, then took the lock, opened the session and set the format on that answer. The lock doesn't close the gap: Apple's header describes it as exclusive access to *configure* the device, and says nothing of another process starting a stream. A start without the lock had the same gap, and a failed lock is itself a sign someone else has the camera |
| B | A framing gesture can be saved to a camera connection it wasn't made on | **Confirmed.** The gestures watched a Boolean that stays true when one capture id replaces another, and the model queued writes with no check before the bridge call. Only replies were checked |
| C | Escape during a chart drag makes two Undo steps | **Confirmed.** The point editor going away finished *any* unfinished curve drag, the chart's included. Going on moving then began another |
| D | A button change made while the hold-to-scroll settings are first being read leaves them stale | **Confirmed, latent** (only the hidden MX Anywhere 3S has the setting) |
| E | Format controls after a refused preview | **Confirmed.** The frame-rate menu is enabled and empty, and the note speaks of a preview that isn't showing |

## What changes

**A.** The start becomes `PreviewStart`, an ordered procedure over a small protocol, so its order can be tested without AVFoundation. It settles who has the camera, takes the lock (three tries), opens the session, then asks **again** right before setting the format, and sets it only if the camera was free both times or a resolution was just picked. Without the lock it never starts: an unlocked session resets the camera's format, and nobody can promise the camera stays free while it does. One extra question on an ordinary start, no extra wait.

**B.** Each drag and pinch belongs to the connection it began on (`FramingGestures`' state moves to a tested type, `FramingHold`). `CameraModel` takes the connection with every live or saved change made by a gesture or slider and refuses another's. Calls waiting in its queue check the connection again right before the bridge is called.

**C.** The model tells a drag in hand from one that's over. The point editor going away finishes only its own sliders' drag. Once a drag has been finished for it, nothing more it says counts until another begins.

**D.** A change made before the first settings read has answered is owed a read, and gets it when that read shows the mouse has the setting. The MX Master 4 gets none.

**E.** What the Format menus offer and say moves to a tested type, `StreamChoices`.

**Tests.** The camera, pointer and button models join the test target and run against a fake bridge, made with the initialiser UniFFI generates for that. The tests named in the review are corrected.

## Acceptance

- Each new regression test fails with the old behaviour put back, and passes with the fix.
- `scripts/test-app.sh` and a Debug build pass on the final tree; `check_glass.py` is clean on every changed view; nothing under `crates/` changes.
- No app is launched: a Debug copy writes to the real camera when it sees it.
- What only hardware can show is listed for the desk, and the merge waits for it.

## Results, 2 Jan 2027

### The findings

| # | Verdict | Fix | Commit |
|---|---|---|---|
| A (P1) | Confirmed | Asked again with the lock held, right before the format. Free only if free both times. No lock, no start | `587be051` |
| B (P2) | Confirmed | Gestures, the waiting zoom, sliders and queued calls each keep the connection they're for | `ef476b19`, `52ca76ac` |
| C (P2) | Confirmed | Escape finishes only a drag of the point's own sliders. A drag finished for it says nothing more | `6e5e459f` |
| D (P3) | Confirmed, latent | A read is owed after a change during the first one | `dd518a12` |
| E (P3) | Confirmed | Frame rate off with nothing streaming; the note says the preview isn't running | `428e9069`, `52ca76ac` |
| Tests | Confirmed: each test named in the review was weaker than its name | See below | `9298145e`, `c90fc7c6`, and with each fix |
| Documents | Confirmed, the counts included (+5 and +4) | Dated corrections in `phase-14.md`; `DESIGN.md`, `PLAN.md`, `CHECKS.md` | `4e7c155b` |

`HANDOVER.md` and `concept.html` needed no change.

### The seven findings of Phase 14, now

1. **Camera format on reconnection:** the gap left in it is A. Fixed in code; waits for the Brio.
2. **Stale buttons after a quick app switch:** fixed in 14, unchanged. Its test of a late read now looks before another answer can hide a fault.
3. **Overlapping labels:** fixed in 14, unchanged. `DESIGN.md` now says when labels shorten.
4. **Camera settings after a disconnect:** replies were fixed in 14; what's sent is B.
5. **Thumb wheel pair:** fixed in 14, unchanged. The half-set test is labelled defensive.
6. **The "only" hint:** fixed in 14, unchanged.
7. **Hold-to-scroll and the map:** the gap left in it is D. Fixed; still latent.

### Checks

- `scripts/test-app.sh`: 458 tests in 54 suites before, **507 in 58 suites** after, all passing.
- Debug build of scheme `MXBar`: succeeded after each group of changes and on the final code. No baseline build was made before the first change.
- `check_glass.py --target 27.0` on every changed app file: no errors or warnings; one note, older than this phase (a text field style deprecated in 27.2, in `DesignKit.swift`).
- `git diff --check` clean. Nothing under `crates/` changed.
- **The tests fail without the fixes.** With the old behaviour of A to E put back together, 17 of the then 505 tests failed, at least one for each finding. The two tests added after that, for the review's points, weren't run against the code before them.
- Nothing was launched, and no camera, light or mouse was touched.

### Tests

Net +49: `PreviewStartTests` 15, `CameraConnectionTests` 13, `StreamChoicesTests` 7, `LightCurveHistoryTests` 6, `HoldToScrollLinkTests` 5, `StageLayoutTests` 2, `CameraUseTests` 1. The camera, pointer and button models now run in tests as they are, on a stand-in for the bridge that can hold a call half way.

### Review

An independent read of the code diff found no serious fault and two smaller ones, both confirmed and fixed in `52ca76ac`: a pinch beginning at the very point an interrupted one had begun was ignored (brought in by the fix for B), and with no resolutions at all the note still said to pick one. The simplifier wasn't run as a separate pass.

### What can't be closed from here

- **The last moment of A.** Another app can start between the second answer and the configuration closing. Neither AVFoundation nor CoreMediaIO offers a way to hold it shut. The window is now one property read and the format call, where it used to include up to half a second of waiting for the lock and the session's setup.
- **A call already in the bridge.** It can't be called back. The bridge also takes up a new camera before telling Swift, so a call sent in that moment reaches the new one. Closing it needs the bridge to be told which connection a call is for; not done, since the bridge was out of scope.
- **A drag of a curve point or capsule slider that's interrupted and then begun again at exactly the same point** is ignored that once. The pointer has to come back to the very same spot.
- `aLiveValueStillWaitingWhenTheCameraChangesIsNotSent` relies on the glide's timer having run within 150 ms. On a starved Mac it could pass without testing anything; it can't fail wrongly.
- How SwiftUI reports an interrupted pinch or system slider is known from its documentation and reading, not from seeing it.
- Phase 14's known debt stands, except its line on the preview's start and the hold-to-scroll link having no unit test: both now do.

### At the desk

This replaces Phase 14's camera and key light list for the merge. Install the branch first (`scripts/install.sh`, with your say-so) and quit Logi Options+.

**Before merging.** If any of these fails, don't merge.

1. [ ] In Emmex's camera page, Frame, choose 4K, then close the window. Start a FaceTime or Zoom call with the Brio at another resolution, such as 1080p. *The call's picture is normal.*
2. [ ] During that call, open Emmex's camera page. *The call's picture doesn't jump, freeze or change shape. The note under Format says another app is using the camera and the preview kept its resolution.*
3. [ ] Still in the call, switch the KVM away and back, and open the camera page as soon as the Brio returns. *Once the call has its picture back, it doesn't change again. The note says the resolution was kept, or that Emmex couldn't tell.*
4. [ ] End the call and close Emmex's window. Open the camera page and start the call's video within the same second. Do it five times, a little earlier or later each time. *The call never changes resolution after its picture appears. Emmex shows its preview, or says why not and offers Try Again.* One failure in many tries may be the moment that can't be closed; tell me how often.
5. [ ] During a call, pick another resolution in Emmex. *It changes, in the call as well. If Emmex says it couldn't take hold of the camera instead, nothing changes in the call.*
6. [ ] With nothing else using the camera, open the camera page. *The preview starts at your saved resolution within a second or two.*
7. [ ] Zoom in, hold the picture and drag it, and switch the KVM away and back without letting go. Move a little more, then let go. *The framing that returns is the saved one, and stays when you let go.*

**Ordinary checks.** Tell me if one fails; it needn't hold the merge.

8. [ ] Zoom with the wheel and switch the KVM at once. *The saved zoom comes back, not the one you were scrolling to.*
9. [ ] Zoom in, drag the picture, and press ⌘W before letting go. Reopen, then switch the KVM away and back. *The framing you dragged to returns.*
10. [ ] In Image, drag a slider and press ⌘W before letting go. Reopen. *The slider is where you left it.* (Not known for certain; tell me what happens.)
11. [ ] In Light, hold a point on the curve and drag it, press Escape, keep dragging, and let go. Press ⌘Z once. *The point goes all the way back to where it began, and the Undo button dims if that was the only change.*
12. [ ] Pinch the picture, and mid-pinch press ⌘1. Come back to the camera and pinch again without moving the pointer. *It zooms.*
13. [ ] On the mouse's page, narrow the window slowly past 1060 pt. *The settings tuck away and the mouse keeps its size.* Go to the camera at that width. *Its settings are still beside the picture, until 920 pt.* Widen again and change pages. *Settings you had showing are showing; settings you had hidden stay hidden.*

The other Phase 14 checks (the MX Master 4's) and those of Phases 11 to 13 are still open, as ordinary checks.

### Recommendation

Ready for an independent re-review. Not ready to merge until checks 1 to 7 pass.

## Corrections, 2 Jan 2027 (Phase 14.2)

A third review checked these Results. They're left as written, with these corrections. What was done about them, and the one desk checklist, are in `docs/plans/phase-14-2.md`.

1. **Saved profiles are not independent of the camera.** 14.1 let a waiting rename or deletion through a change of camera as "not the camera's", and a test required it. The bridge looks for the camera when the call runs and saves under that camera's serial number, so it could have been made to another camera's profile of the same name. Saving the preview's resolution had no check before its call either.
2. **The last moment of A was longer than "one property read and the format call".** After the second answer, `setFormat` still went through every format the camera has, its size, its frame rates and its pixel format, and only then set the format and two frame durations, which are applied as the configuration closes.
3. **The tests were not each shown to fail on their own.** With A to E put back together, 17 tests failed, at least one for each finding. That doesn't show that each of the new tests can fail, or which defect each one answers to.
4. **Some tests proved less than their names.** `tryingAgainOnABusyCameraKeepsItsFormat` started two unrelated stand-ins and never touched what decides whether a start was picked. The lock checks would have passed a lock given back twice. Two tests of live values could pass because a timer hadn't run. `aProfileRenamedAsTheCameraChangesIsStillRenamed` required the fault in 1.
