# Phase 14.2: final camera reliability and merge preparation

Started 2 Jan 2027 from `979d963f` (the commit reviewed) plus `ab08d320`, one commit of documentation. Swift app, tests and documents only. No redesign, nothing under `crates/`, no merge, no install, no launch.

## The findings, checked against the code

| # | Finding | Verdict |
|---|---|---|
| 1 (P2, blocks the merge) | Queued rename, delete and preview preference can reach another camera | **Confirmed.** `rename_profile`, `delete_profile` and `set_preview_mode` each call `connected_brio()` when they run, and save under `config_key`, which holds the camera's USB serial. Phase 14.1 exempted the first two, and the third was never checked before its call |
| 2 (P2) | A waiting wheel zoom undoes a newer change | **Confirmed.** Its ticket is still good on the same camera. Applying a profile had a second fault beside it: a zoom still gliding went on being sent after the profile |
| 3 (P2) | An older panel restores the old preview preference | **Confirmed**, reachable: Format doesn't wait for the camera to be read, and every panel set the preference. The reverse too: a pick whose save failed or was dropped stayed in memory |
| 4 (P3, latent) | A failed corrective read leaves hold-to-scroll stale | **Confirmed.** The bridge reports mice only when they change, and `seen` skips a report with the same revision |
| 5 (P3) | Resolution enabled with nothing to choose | **Confirmed** |
| Startup interval | Formats are looked up after the last look at who has the camera | **Confirmed**; can move before it |
| Found on the way | A pick made with no preview showing would have kept its permission for the next automatic start | Not reachable from the interface today; closed, as the state moves to a tested type anyway |

## What changes

1. Every queued call checks its connection right before the bridge. An obsolete one is dropped, whatever it was for.
2. `CameraModel` counts what sets the zoom. The wheel's zoom is saved only if nothing has set it since. A profile also ends any glide.
3. The preference has one owner that knows what's saved and which pick is the latest. A panel asked for before the latest pick doesn't change it; a pick that fails or is dropped gives way to what's saved.
4. The link remembers that the settings on show are older than a button change until a read asked for afterwards answers. Until then, the next report of the mouse reads it again: one read a report, and none for a mouse without the setting.
5. The menu is enabled by the sizes it lists.
6. The format and frame duration are found before the last look.

Tests run on a stand-in bridge that keeps a saved configuration per camera.

## Acceptance

- A call still waiting in the app for one camera changes nothing saved for another, or for the same one after it has been away.
- No older zoom or preference replaces a newer one.
- Each substantive fix has a test that fails with its defect put back on its own.
- All tests and a Debug build pass on the final tree; nothing under `crates/` changes.

## Results, 2 Jan 2027

All five findings held and are fixed. None was rejected.

| # | What was done | Where |
|---|---|---|
| 1 | Rename, delete and the preview's resolution are checked against the connection right before the bridge is called, like every other call. A dropped one says nothing: the page shows what's saved when the camera is back | `CameraModel` |
| 2 | The model counts what sets the zoom; the wheel saves only if nothing has since. A profile also ends the glide | `ScrollZoom`, `CameraModel`, `CameraPanelView` |
| 3 | `PreviewPreference` decides what the preview opens at; `PreviewRequest` holds whether a start was picked | `PreviewPreference`, `CameraModel`, `CameraPreview`, `AgentModel` |
| 4 | The link stays "behind" until a read asked for after the change answers; the next report asks again, once | `HoldToScrollLink`, `PointerModel` |
| 5 | The menu follows the sizes it lists | `StreamChoices` |
| Startup | The format and frame duration are found before the last look | `CameraPreview`, `PreviewStart` |

| Commit | |
|---|---|
| `ce666fb1` | docs: plan phase 14.2, the last pass before the desk |
| `806fdeea` | fix(app): make no waiting change to a camera's saved profiles or resolution once the camera has changed |
| `297195ad` | fix(app): let a reset, profile, pinch or slider stand against an earlier turn of the wheel |
| `1486ca90` | fix(app): keep the resolution just picked when older camera settings arrive after it |
| `38141a1c` | fix(app): find the camera's format before the last look at who is using it |
| `1063d0bf` | fix(app): read hold-to-scroll again after the read it was owed failed |
| `b449cacf` | fix(app): offer no resolution menu when none of the camera's sizes is on it |
| `9eb05528` | refactor(app): work out the room beside the stage in the one tested place |
| `3773f638` | fix(app): keep a resolution that was saved just as the camera went |

### Checks

- `scripts/test-app.sh`: **536 tests in 60 suites passed** (507 in 58 before this phase).
- Debug build of the MXBar scheme: succeeded. One earlier attempt was cancelled as the project file changed under Xcode; it built when run again.
- `check_glass.py --target 27.0` on every changed app file: no errors or warnings. `git diff --check`: clean.
- The branch against `master`: nothing under `crates/`, `Cargo.toml` or `Cargo.lock`; no TOML in Swift; the key light's state in `UserDefaults`; the MX Anywhere 3S hidden; no AI attribution.
- Nothing was installed or launched, and no device was touched. No view's appearance was changed, and none was looked at on screen.

### Defects put back

Each was put back alone, in a copy of the project, and the whole suite run. Every one was caught.

| Defect | Tests that failed |
|---|---|
| Profile calls ignore the connection | `aSavedChangeStillWaitingIsMadeToNoCamera`, `aWriteStillWaitingWhenTheCameraChangesIsNotMade` |
| Saving the resolution ignores it | `aSavedChangeStillWaitingIsMadeToNoCamera`, `aPickLostWithTheCameraIsForgotten`, `anotherCameraBringsItsOwn` |
| A queued live value ignores it | `aLiveValueStillWaitingWhenTheCameraChangesIsNotSent` |
| A drag ignores it | `liveValuesForTheCameraBeforeAreNotSent` |
| The wheel saves over a newer zoom | five in `CameraZoomTests`: reset, profile, slider, pinch, leaving after a reset |
| A profile isn't counted as a zoom | `aProfileAfterTheWheelStaysAsItIs` |
| A profile leaves the glide going | `aProfileEndsTheGlide` |
| An older panel sets the resolution | `aReadFromBeforeAPickDoesNotUndoIt`, `theLastOfSeveralPicksStands` |
| A pick that failed stays | `aPickThatIsNotSavedGivesWayToWhatIs`, `aPicksFailureLeavesALaterOneAlone` |
| A pick lost with the camera stays | `aPickLostWithTheCameraIsForgotten` |
| A pick saved as the camera went is forgotten | `aPickSavedAsTheCameraWentIsKept` |
| A failed catch-up is forgotten | `aFailedCatchUpIsMadeGoodAtTheNextReport` |
| The menu is on with nothing in it | `modesThatAreNotOfferedAreNotAChoice` |
| Try Again keeps the pick's permission | `aPickCountsForOneStart`, `tryingAgainAfterARefusedPickKeepsTheOtherAppsFormat` |
| The lock is given back twice | `aSessionThatWontTakeTheCameraOrRunGivesTheLockBack` |

Not shown this way: the other new tests, which mostly say what must go on working; where the format is looked up, which needs a real camera; and `StageLayout`, a move with no change of behaviour.

### Tests corrected

- `aProfileRenamedAsTheCameraChangesIsStillRenamed` required finding 1's fault. It's replaced by tests of what each camera has saved.
- The Try Again test goes through the state the app uses. Every start in `PreviewStartTests` now checks that the lock is given back exactly once, or kept while running.
- The two live value tests take the glide's tick themselves, with no fixed wait.
- The pinch test says it covers what follows from being told a pinch ended, not SwiftUI's telling.
- `StageScaffold` takes its room beside the stage from the tested `StageLayout`. The saved-preference tests still cover the decision, not `AppStorage`.

### Review

An independent reading of the whole diff found nothing serious and three narrow faults. One was new here and is fixed: a resolution saved just as the camera went was forgotten for one start. The second is the first limit below. The third is left: a wheel zoom less than 400 ms old is lost if the profile chosen over it fails to apply; the error is shown.

### What can't be closed from here

- **A call the bridge has already started**, and one sent in the moment after the bridge takes up a different camera and before it tells the app. The second needs two cameras swapped with no gap. Closing it needs the bridge to be told which connection a call is for, and the bridge was out of scope.
- **The last moment before the format is set.** What's left after the second answer is the decision, a check that the start is still wanted, setting the format and two frame durations, and closing the configuration, which is when they take effect. Nothing in AVFoundation or CoreMediaIO can hold that shut.
- **How SwiftUI reports an interrupted pinch or system slider** is known from reading, not from seeing it.

### Deferred

- **Hold-to-scroll when the mouse is first read before its abilities are known.** Suspected, older than this branch, and not shown to happen. The setting belongs only to the MX Anywhere 3S, which is hidden. Look at it when that tab returns.

### Recommendation

**Ready for hardware acceptance.** No known fault in the code blocks the merge. Ready to merge once the thirteen checks below pass; not before.

## Corrections, 2 Jan 2027 (Phase 14.3)

A fourth review checked these Results. They're left as written, with these corrections; what was done is in `docs/plans/phase-14-3.md`.

1. **Two cameras swapped with no gap can go unnoticed for longer than a moment.** The bridge finds a camera's saved settings by its USB serial number, but tells the app only its name and capture id, and the capture id comes from the USB port and the model. Two identical cameras swapped on the same port between two scans can look like the same one. The bridge then holds the new camera and reports no change, so the app goes on showing the first one's settings, and changes made there are saved for the second, until a change is noticed. Nor are the second's saved settings written to it. This is accepted: Emmex is for one Brio.
2. **Finding 3 wasn't fully closed.** Another camera could start at the last one's resolution before its own was read, and a pick that failed stayed if nothing was known to be saved. Both are fixed in Phase 14.3.
3. **Check 49 was wrong about the camera's page.** Its panels don't tuck away under 920: they float over the picture. Corrected below, with additions to checks 5 and 15.

## At the desk: the one checklist

This replaces every earlier list: Phases 11 to 14.1 and `docs/desk-checks.md`. Nothing here has been done yet. **Tick the checks here.** If one fails, note its number, what you saw and the exact words of any message.

**Before you start.** Emmex has to be installed from this branch after Phase 14.3, which came after the copy installed on 2 Jan 2027 (`d51ac981`); ask for that. Plug in the KVM with the MX Brio, the light's dongle and the MX Master 4's receiver. Quit Logi Options+.

"The camera page" is the MX Brio tab; Frame, Light and Image are the three sections beside its picture. ⌘1 goes to the mouse and ⌘2 to the camera. "Switch the KVM away and back" means to the other computer and back to this Mac.

### Before merging

All thirteen block the merge: if one fails, don't merge. One Brio is enough for all of them.

**1. Sharing the camera** [ ]
- Prepare: on the camera page, Frame, choose 4K. Close the window. Start a FaceTime or Zoom call with the Brio at another resolution, such as 1080p.
- Do: open the camera page during the call.
- Expect: the call's picture stays as it was. The note under Format says the preview kept its resolution.
- Failure: the call's picture jumps, freezes or changes shape.

**2. The KVM during a call** [ ]
- Prepare: as 1, still in the call.
- Do: switch the KVM away and back. Open the camera page as soon as the Brio returns.
- Expect: once the call has its picture back, it doesn't change again. The note says the resolution was kept, or that Emmex couldn't tell.
- Failure: the call's picture returns and then changes resolution or freezes.

**3. Both starting at once** [ ]
- Prepare: 4K still chosen in Emmex. End the call and close Emmex's window.
- Do: open the camera page and start the call's video within the same second. Do it ten times: some with the call first, some with Emmex first, some together.
- Expect: the call never changes resolution after its picture appears. Emmex shows its preview, or says why not and offers Try Again.
- Failure: the call's picture appears and then changes. Write down how many of the ten: a very short moment can't be closed, so one in many may be that. Any failure still holds the merge until we've talked about it.

**4. Choosing a resolution during a call** [ ]
- Prepare: in a call, with the camera page open.
- Do: choose another resolution under Format.
- Expect: it changes, in the call too. Or Emmex says it couldn't take hold of the camera, and nothing changes.
- Failure: the call's video stops for good, or Emmex shows one resolution while using another.

**5. Emmex alone** [ ]
- Prepare: nothing else using the camera. Choose 4K, then close the window.
- Do: open the camera page. Then quit Emmex, open it again and go straight to the camera page.
- Expect: both times the preview starts within a few seconds, and Format says 4K.
- Failure: no picture, or another resolution.

**6. Dragging the picture through a KVM switch** [ ]
- Prepare: zoom in, and remember the framing.
- Do: hold the picture and drag it. Without letting go, switch the KVM away and back. Move a little more, then let go.
- Expect: the framing from before the drag returns, and stays when you let go.
- Failure: the picture jumps to where you were dragging once the camera is back.

**7. The wheel and a KVM switch** [ ]
- Prepare: set a zoom with the slider and let go.
- Do: turn the wheel over the picture and switch the KVM away at once. Switch back. Do it three times.
- Expect: the camera returns at the slider's zoom or the wheel's, and stays there. Either is right: the wheel's zoom is saved 0.4 seconds after it stops, and Emmex looks for the camera only every 2 seconds, so it may be saved before the camera goes.
- Failure: the zoom changes again after the camera has come back, or the old zoom is shown while the picture has another.

**8. Closing the window during a drag** [ ]
- Prepare: zoom in.
- Do: drag the picture and press ⌘W before letting go. Open the window again. Then switch the KVM away and back.
- Expect: the framing you dragged to, both times.
- Failure: the earlier framing returns either time.

**9. Escape during a curve drag** [ ]
- Prepare: the Light section.
- Do: hold a point on the curve and drag it. Press Escape, keep dragging, let go. Press ⌘Z once.
- Expect: the point goes all the way back to where it began.
- Failure: it goes back only part of the way, or needs a second ⌘Z.

**10. An interrupted pinch** [ ]
- Prepare: the camera page, pointer over the picture.
- Do: pinch, and press ⌘1 with your fingers still down. Press ⌘2 to come back. Pinch again without moving the pointer.
- Expect: it zooms.
- Failure: the second pinch does nothing.

**11. The wheel, then a reset** [ ]
- Prepare: the camera page, Frame.
- Do: turn the wheel over the picture, then double-click the picture at once. Wait two seconds. Do it again with Reset Framing if you can reach it quickly enough.
- Expect: the picture goes to its default framing and stays there.
- Failure: it resets and then zooms by itself.

**12. Choosing a resolution while the settings load** [ ]
- Prepare: 720p chosen in Frame.
- Do: switch the KVM away and back. As soon as Format can be used, and if possible before the other settings have filled in, choose 4K. Once they have, close the window and open it again.
- Expect: the preview starts at 4K.
- Failure: it starts at 720p.

**13. Changing tab during a drag** [ ]
- Prepare: zoom in.
- Do: drag the picture and press ⌘1 before letting go. Come back. Then drag the picture again and let go.
- Expect: the first drag's framing is kept, and the second drag moves the picture as normal.
- Failure: the first framing is lost, the picture jumps, or the second drag does nothing.

### Ordinary checks

None of these blocks the merge. Tell me about any that fails. Unless a row says otherwise, have everything plugged in.

| # | Prepare | Do | Expect | Failure |
|---|---|---|---|---|
| **Camera** | | | | |
| 14 [ ] | Image | Drag a slider, press ⌘W before letting go, reopen | The slider is where you left it. Not known for certain | It's back where it was, or the picture and slider disagree |
| 15 [ ] | Only if it's easy: a second USB port for the Brio | With the page open, move the Brio to the other port | The settings empty and fill again, and the preview comes back at your saved resolution | Old values, an error or another resolution stay |
| 16 [ ] | Camera page open | KVM away and back | The same, and the bottom bar is at full height at once | Old values, an error, or a jump in layout |
| 17 [ ] | A saved profile of your own | Turn the wheel over the picture and choose the profile at once | The profile's zoom stays | It zooms by itself |
| 18 [ ] | The same | Rename it, then delete it, leaving the KVM alone | The list follows each time | The old name stays |
| 19 [ ] | Frame | Try field of view, zoom, pan, tilt, Reset Framing, drag and wheel, and 4K's warning | Each does what it says | One does nothing |
| 20 [ ] | Image | Exposure and white balance to by hand and back; anti-flicker | The rows that depend on them dim and return | A dimmed row stays so |
| 21 [ ] | Picture live | Change section; hide and show the panels (⌃⌘I) | The picture never flickers | It restarts |
| 22 [ ] | Picture live | Choose your own profile, then a built-in one | The line about saving comes and goes; the picture keeps its size | The picture resizes |
| 23 [ ] | A short window | Scroll a section; drag a slider and a curve point | A hairline under the picker; dragging doesn't scroll | The section scrolls instead |
| 24 [ ] | Window under 920 wide | Open the panels over the picture | The part beneath is dimmed, the text readable | Text hard to read |
| **Key light** | | | | |
| 25 [ ] | Light | Drag a point, press ⌘1 still holding, come back | The curve is as you left it, Edit says Undo Move Point, and it's there after a relaunch | The change is lost |
| 26 [ ] | A point selected | Drag its brightness slider, press Escape | The change is kept | It's lost |
| 27 [ ] | Light on | Hold a level well off the curve for 10 seconds, Keep, Undo; then Use Auto | The light follows each step; changing section sends it nothing | The light differs from the page |
| 28 [ ] | A point selected | Change section and back; hide and show; ⌘Z and ⇧⌘Z from Frame and Image | Undo and redo work from each | They do nothing |
| 29 [ ] | Frame showing | KVM away, then back, touching nothing | The panel goes to Light, then back to Frame | It jumps or stays |
| 30 [ ] | The same | KVM away, move a level, KVM back | Light stays | It changes under you |
| 31 [ ] | "Turn on with the camera" on, light set by hand | KVM away, wait, back | The light goes dark after its wait; Frame returns | It stays lit |
| 32 [ ] | KVM away | Choose Reset Curve…, and switch back with the question open | The question can still be answered | It vanishes or gets stuck |
| **Menu bar panel** | | | | |
| 33 [ ] | Nothing using the camera | Open it twice | "Starting camera…", then "Live", at one height, as fast as it used to | It changes height or is slow |
| 34 [ ] | In a call | Open it | "In use by another app" | It says Live |
| 35 [ ] | Panel open | Pop Out and Put Back, by button and shortcut; close it while live | The picture moves each time; it says Live as it fades | The picture is lost |
| 36 [ ] | Light on | Move the brightness only | Use Auto beside it alone; "Manual until the light turns off" | Both are marked |
| 37 [ ] | Light off | Move the temperature, then the brightness | Stays off with "Levels for next time", then comes on | It comes on early |
| 38 [ ] | Light on | Hold a level off the curve for 10 seconds, Keep, Undo | The curve changes and changes back | It doesn't |
| 39 [ ] | Panel open | KVM away and back | It says so and recovers | It gets stuck |
| 40 [ ] | A second display, or the icon at the far right | Open it | All of it is on the screen | It's cut off |
| **MX Master 4** | | | | |
| 41 [ ] | Mouse page | Click each dot and each label | The same editor for both, at the label; line, dot and label light together | A wrong or misplaced editor |
| 42 [ ] | All Apps | Change a button, try it, Reset to Default | The mouse follows both times | It doesn't |
| 43 [ ] | Editing › Safari | Change a button, then Same as All Apps | "Safari only" comes and goes, and works in Safari alone | It applies elsewhere |
| 44 [ ] | The same | Change a button, choose another app at once, then Safari | A spinner, then Safari's buttons with the change | Old buttons show |
| 45 [ ] | A button with a hold or swipes | Give Safari its own press, then Same as All Apps | The editor says what it costs; they stop in Safari only, then return | They stop everywhere |
| 46 [ ] | Editing › Safari, thumb wheel | Choose one turn | Both turns show as Safari's own | Only one does |
| 47 [ ] | An app with its own scrolling | Add App…, then Remove; switch between apps | Choosing an app to edit changes nothing on the mouse; scrolling follows the app in front | Scrolling is the wrong app's |
| 48 [ ] | Swipes on three or four thumb-side buttons | Make the window as small as it goes | Labels shorten and never overlap; each opens its editor | They overlap |
| 49 [ ] | Settings showing | Narrow slowly past 1060, then widen; do it on the camera page past 920 | Below 1060 the mouse's settings tuck away. Below 920 the camera's float over the picture. Widening puts each back as you had it | The picture jumps, or the settings don't return |
| 50 [ ] | Settings hidden | Resize past both widths, change pages, relaunch | They stay hidden; shown ones stay shown | The choice is forgotten |
| 51 [ ] | Mouse settings | Open and close groups, relaunch; tracking speed; type a DPI; add and remove a preset | Groups stay as left; the mouse follows | A change is lost |
| 52 [ ] | Mouse page | KVM away and back | The away page, then the map | Old buttons show |
| 53 [ ] | Mouse asleep | Look at the page | Only the rows the mouse itself must change are dimmed | Everything is dimmed, or nothing |
| **Seeing and reaching** | | | | |
| 54 [ ] | System Settings: light appearance, a non-blue accent, Increase Contrast, Reduce Transparency, Reduce Motion, one at a time | Look at the panel and both pages | All readable | Something vanishes or can't be read |
| 55 [ ] | Keyboard only | Tab through both pages; Return opens a label, Escape closes it | Focus goes back to the label; Escape lets go of a curve point | Focus is lost |
| 56 [ ] | VoiceOver on | Go through both pages | Each label once and in full; titles, closed groups and the section picker are named | Something is silent or said twice |

### Yours to decide

Nothing waits on these. The reasoning is in each phase's plan.

- [ ] Menu bar panel: is a clear picture worth the extra row? Should "Auto" and the line under the sliders be darker? (Phase 11)
- [ ] Camera page: one tall glass panel; the picker dimmed rather than hidden with the camera away; the save line taking a little of the picture; the grey Undo, + and trash icons. (12)
- [ ] Mouse page: the closed groups; "Safari only" in the accent colour; an app's press replacing that button's hold and swipes; the Tab order; Escape not closing settings opened over the map. (13)
