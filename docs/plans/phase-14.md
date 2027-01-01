# Phase 14: stabilisation and final review

## Context

Phases 11 to 13 of the "First light" redesign are built on `feat/emmex-redesign` (HEAD `dae1eab5`, 63 commits ahead of `master`, nothing under `crates/` changed, 384 tests). Codex reviewed the whole branch from source, on Linux, with no Xcode and no hardware. This phase checks each of its findings against the code, fixes the ones that are real, adds tests that would have caught them, and leaves the branch ready to merge. It is not a redesign: the look, the interaction model and the image-led button map stay.

The tree is as Codex saw it: no commits since `dae1eab5`, and only the owner's uncommitted `CLAUDE.md` edit, which stays out of every commit.

I read every file Codex named, and the bridge code behind each claim. All seven findings hold. None needs a change under `crates/`. The overlap figures are worked out from the real MX Master 4 markers in the app's cache; nothing else has been run yet, because plan mode allows reading only. Once approved, step 1 saves this plan to `docs/plans/phase-14.md` before any code.

## The findings

| # | Finding | Verdict | Older than the redesign? |
|---|---|---|---|
| 1 | Camera format applied when "in use elsewhere" can't be read | **Confirmed**, plus a second gap Codex only hinted at (a failed configuration lock) | Yes. `CameraActivity.swift` is untouched since `master` |
| 2 | Stale button assignments after switching apps quickly | **Confirmed**, and simpler to reach than Codex's six steps | Partly. `master` showed the wrong app's buttons outright; Phase 13 narrowed it to this |
| 3 | Callouts overlap in short windows | **Confirmed** with the real MX Master 4 markers | The rule is from `master`; Phase 13 made the labels taller ("Safari only", two-line actions) |
| 4 | Camera settings from the last connection survive a disconnect | **Confirmed** | Yes |
| 5 | Thumb wheel: one direction can't follow All Apps | **Confirmed**. Swift and two tests describe a state the bridge never returns | Phase 13 wrote the tests and the list |
| 6 | "Safari only … differ from All Apps" isn't always true | **Confirmed** | Phase 13 |
| 7 | Hold-to-scroll changes leave the button map stale | **Confirmed, latent**: only the MX Anywhere 3S has the setting and its tab is hidden | Yes |

### 1. Camera format during reconnection (P1)

**Cause.** `CameraActivity.isInUseElsewhere` (`CameraActivity.swift:18-27`) answers `false` in three different cases: nobody is streaming, CoreMediaIO hasn't listed the camera yet, and the running-state property couldn't be read. `CameraPreview.run` (`CameraPreview.swift:282-299`) turns `false` into "set my preferred format". `CameraLive` already knows CoreMediaIO can list the camera seconds after the bridge reports it, and retries; the preview doesn't.

**Second gap.** The type's own comment says a capture session resets the device to its preset's format unless this process holds the configuration lock. `run` starts the session even when `lockForConfiguration()` failed (`:296-302`), so a failed lock while another app streams can also change that app's format.

**Fix.** Pure Swift, in `app/`.
- A three-way answer: `CameraUse { free, inUse, unknown }`. A failed lookup or read is `unknown`, never `free`.
- Before the session is built, on the preview's own queue (never the main thread): ask up to 8 times, 0.25 s apart (2 s at most), stopping at the first known answer. "In use" is still confirmed 0.3 s later, as now, in case it was Emmex's own session winding down. The wait ends early if the start has been superseded by a stop or another start.
- The format is set only when the camera is **known free**, or a resolution was **just picked**. Unknown is treated like in use: the preview runs at whatever format the camera has, with the lock held so nothing resets it.
- Without the lock, the session starts only if the camera is known free. Otherwise the preview doesn't start and says "The camera is busy in another app, so Emmex left it alone."
- The Format note gains a third wording for unknown: "Emmex couldn't tell whether another app is using the camera, so the preview kept its resolution. Picking one here sets it."
- No new polling, no restart loop: one bounded wait per start, and a start still happens only when a preview comes on screen, the camera appears, or a resolution is picked.

**Tests** (new pure file `CameraUse.swift` in the test target): unknown never authorises a format change; unknown then free settles as free; persistent unknown stays unknown after the bounded tries; "in use" that clears on the second look is free; a pick sets the format whatever the answer; no lock and not known free means no start. The probe and the pause are injected, so nothing sleeps.

**Needs the desk.** The real sequence (another app streaming, KVM away and back) and whether a lock ever fails in practice.

### 2. Stale button assignments (P2)

**Cause.** `ButtonsModel` keeps the last panel it accepted and shows it whenever its `app` equals the app named (`shownPanel`, `ButtonsModel.swift:19`). It accepts a reply only if the reply's app is the one shown *when it arrives* (`:186`). So: Safari shown, change a button, pick Mail before the write returns (the write's reply is dropped), pick Safari again. The old Safari panel, from before the write, is shown at once as current and editable, before the new read returns. If that read then fails, the old panel stays, with no Try Again and no retry (`seen` thinks a panel is there). A → B → A is enough; no failure is needed to see stale buttons briefly.

Also confirmed: a read that fails for a profile no longer shown still sets the problem line, which then describes the wrong profile.

**Fix.** The state and its rules move out of the model into a pure value, `ButtonsState`, which the model drives (the pattern `PanelRetry` and `ProblemState` already use).
- An epoch that moves on every time the profile shown changes (`show`, removing the open app) and when the mouse goes.
- Every request carries the epoch it was made in. A panel is shown only if it answers a request from the current epoch.
- A reply from an older epoch never becomes the panel. If it was a successful **write**, it still clears the problem line (the change was saved). If it was a failed **write**, the failure still shows. If it was a failed **read**, it is dropped: it says nothing about the profile now shown.
- The last panel is still kept for the list of apps in the Editing menu, so the menu doesn't empty while a profile loads.
- The serial queue and the order of calls are untouched; no write is dropped or reordered.

**Tests** (`ButtonsStateTests`): replies delivered in chosen orders, with no threads. A → B → A shows nothing until A's new read returns; a late write reply for A never shows under B or under the later A; A's new read failing leaves no panel, so Try Again and retry apply; a late failed read for B doesn't set the problem under A; a failed write still shows after a switch; removing the open app; the mouse going and coming back mid-read; All Apps ↔ app; an added app with no saved override; the busy count stays right when replies are dropped.

**Needs the desk.** Nothing new; the rapid-switch item is already on Phase 13's list.

### 3. Overlapping callouts (P2)

**Cause.** `ButtonMapLayout.place` (`:58-74`) pushes labels down, pulls them back up from the bottom, then clamps each negative one to zero on its own. When a column needs more height than the map has, the top ones pile up at zero.

**Measured** with the real markers (left column: gesture button, forward, haptic panel, back) and the real heights (115 pt for a five-direction gesture label):

| Map height | Gesture labels on the left | Overlap |
|---|---|---|
| 360 pt (the smallest) | 3 | 47 pt |
| 360 pt | 4 | 112 pt |
| 382 pt (720 × 540 window) | 3 | 25 pt |
| 382 pt | 4 | 90 pt |
| 542 pt (700 tall) and up | any | none |

Codex's figures are right. With one gesture button (the default) or two, nothing overlaps at any size. It takes three or more gesture buttons on the left and a window under about 640 pt tall.

**Fix.** The mouse, its dots, lines, labels and editors stay as they are.
- **A compact label when a column doesn't fit.** A gesture label then shows its press and, under it in caption, "and 4 swipes" (62 pt instead of 115). All of it stays in the label's help and for VoiceOver, and in the editor. Only the crowded column compacts, and only when it would otherwise not fit. Four compact labels need 266 pt, which fits the smallest map.
- **The placing rule can't overlap.** After fitting to the bottom, labels are laid out again from the top, so if a column still couldn't fit it would run off the bottom rather than stack.
- **Dot targets never overlap**: a target's radius is capped at half the distance to its nearest neighbour (today the 6 pt minimum wins, by half a point at the smallest render).
- **Hover can't go stale**: the lit control is cleared when the settings come over the map or the map's size changes.
- **The no-render grid scrolls.** At the smallest window with the settings open it has 296 pt and seven cards, which don't fit; nothing scrolls today.

**Tests** (`ButtonMapLayoutTests`): the real seven markers and real aspect; every mix of one to five gesture labels, with and without "only" lines and two-line actions, at 360, 382, 542 and 737 pt: no two labels intersect and none leaves the stage; a column that fits keeps full labels; targets never intersect at any size.

**Needs the desk.** Nothing; checked in the Debug copy with a crowded stand-in.

### 4. Camera settings after a disconnect (P2)

**Cause.** `CameraModel.clear()` (`:44-49`) empties the panel, but a bridge call already in flight still lands in `finish` (`:195-205`), which puts its panel back, clears or sets the problem line, and hands the preview its preferred mode. After a reconnect whose own read fails or is slow, the page shows the last connection's values as current. A late "isn't connected" error can also appear after the camera is back.

**Fix.** The same shape as finding 2: a pure `CameraSettingsState` with a connection epoch that `clear()` moves on. A reply from an older connection changes nothing (no panel, no problem line, no preferred mode) and only settles the busy count. `setPreviewMode`'s failure is gated the same way. Gliding is already stopped by `clear()`. Re-applying the saved profile on reconnect is the bridge's and is untouched, as are the inspector's section and the curve's selection.

**Tests** (`CameraSettingsStateTests`): an old success after `clear()` leaves no panel and announces nothing; an old failure leaves no problem; after clear and a new read, an old reply arriving first or last changes nothing; the new read failing leaves no panel and its own problem; repeated clears; the busy count.

**Needs the desk.** A KVM switch during a settings read (hard to time by hand; the tests carry it).

### 5. Thumb wheel overrides (P2)

**What the bridge does** (`thumb_wheel.rs:181-248`, `bindings.rs:427-441`): an app's wheel is a pair. Reading fills a missing direction from All Apps; writing always stores both directions, for every app that has a wheel. So a panel from the bridge has both of an app's directions or neither, and once Safari has its own Turn up, its Turn down is frozen at what All Apps had that day. The editor already can't clear one direction (the picker has no "Same as All Apps" item); only the Same as All Apps button removes the pair.

**Fix**, Swift only:
- "As in All Apps" lists both turns until the app has a wheel of its own, then nothing.
- One line in the app's thumb wheel editor, before the change: "A turn chosen here gives Safari its own wheel: both turns are saved for it." After: "Safari has its own wheel. Its turns no longer follow All Apps."
- A half-set wheel, which only a hand-edited file could produce and the bridge would fill in anyway, shows All Apps' action for the missing turn instead of the words "Same as All Apps".

**Tests.** The two tests built on half-set wheels are replaced by ones on states the bridge returns: neither set (both follow), both set (none follow, both "only"). One defensive test keeps the half-set case from crashing or lying.

**Not in this phase.** Letting one direction follow All Apps would need the bridge to store directions separately. That is a product decision; I'd leave it.

### 6. "Differ from All Apps" (P3)

**Cause.** `hint` (`ButtonScope.swift:143-151`) tests whether an override exists, not whether it differs. Safari can store Browser Back where All Apps already has Browser Back.

**Fix.** "Buttons marked “Safari only” have their own setting in Safari." It claims ownership, which is always true, and nothing about the result. The case Codex adds (same press, but the hold or swipes gone) is already covered by the editor's line from Phase 13.

**Tests.** An override identical to All Apps is still marked and the hint makes no claim of difference; an app press on a button with a hold shows only the press, marked "only".

### 7. Hold-to-scroll and the button map (P3, latent)

**Cause.** `PointerModel.setWheelHold` changes the button's binding in the config. `ButtonsModel` re-reads only when the mouse gains its identity or has no panel; the agent's `settings_revision` counts hardware settings, not config. So the map keeps the old binding. The other way round too: changing Back's binding in the map doesn't refresh the Scrolling rows.

**Fix.** `AgentModel` wires the two models for the same mouse: after a *successful write* in one, the other re-reads. A read triggers nothing, so there's no loop, and it's skipped for a mouse with no hold-to-scroll setting, which is the MX Master 4. The MX Anywhere 3S stays hidden.

**Tests.** The rule "which writes ask the other model to read" as a pure function.

## Per-app overrides: documents

The editor's warning (an app's press replaces the whole button there) stays. Statements of the old claim get a clarification beside them, not a rewrite:
- `docs/emmex-redesign/HANDOVER.md:77` ("inherited holds and gestures") and `CHECKS.md:42` ("Hold and gesture inheritance intact"): a dated note saying what the agent does.
- `docs/emmex-redesign/concept.html:419` ("Holds and gestures follow All Apps."): the line corrected, since the page is the study people click through.
- `ButtonsModel.swift:242`: the error "holds and gestures stay in All Apps" reworded; the bridge raises it only when asked to set a hold or swipe for an app, which the editor doesn't offer.
Phase plans and their Results are left as written.

## Writes on navigation and interrupted drags

A separate read-only audit traced every item on the brief's list from view to model. I checked its two defect claims against the code myself.

**Navigation: no accidental write found.** Opening and closing the Editing menu, an editor, a disclosure, the inspector, the menu bar panel; switching Frame, Light and Image; changing tabs; crossing the narrow width: none writes to a device or to saved settings. What they store is UI state (which disclosure is open, whether the inspector is hidden, the window's frame).

**Deliberate, and staying:**
- **Reading a profile's buttons can save missing defaults.** The bridge saves only when the mouse is online and identified and one of its five own-default buttons has nothing stored. It normally happened when the mouse appeared.
- **A preview coming on screen starts the camera**, which sets the format when the camera is free (finding 1 tightens "free"), and the light follows the camera actually streaming.
- **Leaving the camera tab saves an unfinished framing gesture**; a disconnect drops it.
- **Coming back to Emmex from an app with its own scrolling puts normal scrolling back.** That's from activation, not navigation.

**Interrupted drags: two real gaps, both fixed in this phase.**
- **A curve point let go of by nothing.** While a point or its sliders are dragged, the curve and the light change but nothing is saved until release. If the view goes away first (Escape deselects the point, ⌃⌘I hides the inspector, ⌘W closes the window), the light uses the new curve, the saved one is the old one, and the next edit's undo swallows the lost one. Fix: when the curve's view goes away or its point is deselected with a drag unfinished, finish it: save and record one undo step. Phase 12's sections added a way to reach this.
- **A framing drag when the window closes.** Changing tab saves it; closing the window doesn't (`CameraPanelView.swift:189` stops scrolling only). The camera keeps the dragged value while the saved one is the old one, and the next saved change would carry it along. Fix: the same `endGestures()` on disappearing.

**Not settled by reading, left for the desk:** whether a system slider on the camera's Image section reports its end when its view is removed mid-drag. If it doesn't, the same mismatch could happen there. I won't add a guess; it's on the desk list (drag an Image slider and press ⌘W before letting go).

The key light's own sliders and the mouse's sliders are sound: the first are saved by the minute tick and on quit, the second write nothing until release.

## The mouse breakpoint: a recommendation

At 920 pt wide the settings sit beside the map and the stage has 496 pt. Two label columns take 372 of it, leaving 124 pt for the mouse. One point narrower the settings tuck away and the mouse is 263 pt wide.

| Window (700 tall) | Mouse beside the settings | Mouse with settings tucked |
|---|---|---|
| 920 | 124 × 200 | 263 × 423 |
| 960 | 164 × 264 | 263 × 423 |
| 1000 | 204 × 328 | 263 × 423 |
| 1060 | 263 × 423 (full) | 263 × 423 |

At 124 pt the dots for Back and the thumb wheel are 13.5 pt apart.

**Recommendation: the mouse page tucks its settings below 1060 pt; the camera page stays at 920.** 1060 is the width at which the mouse is no longer squeezed at the window's usual heights. The cost: between 920 and 1059 pt a mouse page opens with its settings tucked, one ⌃⌘I away. The saved choice and the "for the moment" behaviour are unchanged. To do it, the window's width gets one owner and each page asks with its own threshold, because the camera page stays alive behind the mouse page and the two mustn't disagree.

I'll look at 920, 1000 and 1060 in the Debug copy first. If the captures don't bear the numbers out, 920 stays and the Results say why.

## Decisions I've made (say if you'd rather otherwise)

1. **Unknown camera use is treated as in use.** Up to 2 s of asking, then the preview runs at the camera's own format.
2. **No lock and not known free means no preview**, with a line saying why. Today it starts anyway.
3. **Crowded labels compact** ("and 4 swipes") rather than shrink their type or drop the lines.
4. **The mouse breakpoint moves to 1060 pt**, subject to what the captures show.
5. **The thumb wheel's pairing is explained, not changed.**
6. **No install at the end without your say-so.** The checkpoint asks.

## Files

| File | Change |
|---|---|
| `app/MXBar/CameraUse.swift` (new, pure, in the test target) | `CameraUse`, the bounded settle over an injected probe, and the start decision |
| `app/MXBar/CameraActivity.swift`, `CameraPreview.swift`, `CameraPanelView.swift` | Three-way answer; the wait; the decision; why the format was kept; the third note |
| `app/MXBar/CameraSettingsState.swift` (new, pure) + `CameraModel.swift` | Connection epoch; the model drives the state |
| `app/MXBar/ButtonsState.swift` (new, pure) + `ButtonsModel.swift` | Request epoch; what each late reply may do |
| `app/MXBar/ButtonMapLayout.swift`, `ButtonMap.swift` | Compact labels, placing rule, target cap, hover, scrolling grid |
| `app/MXBar/ButtonScope.swift`, `ButtonMap.swift` | Thumb wheel list and line; the hint |
| `app/MXBar/AgentModel.swift`, `PointerModel.swift`, `ButtonsModel.swift` | The two models tell each other of a saved change |
| `app/MXBar/StageLayout.swift`, `StageScaffold.swift`, `DevicePageKind.swift` | A page's own tuck width (if decision 4 stands) |
| `app/MXBar/KeyLightModel.swift`, `LightCurveHistory.swift`, `LightSection.swift`, `CameraPanelView.swift` | Unfinished drags finished when their view goes away |
| `app/MXBar/MousePreviews.swift` | Debug states: a crowded map at the smallest window; no render, narrow, settings open |
| `app/MXBar.xcodeproj/project.pbxproj` | Hand edit: the three pure files into the test target |
| `app/MXBarTests/` | `CameraUseTests`, `CameraSettingsStateTests`, `ButtonsStateTests` (new); additions to `ButtonMapLayoutTests`, `ButtonScopeTests`, `StageLayoutTests` |
| `docs/emmex-redesign/HANDOVER.md`, `CHECKS.md`, `concept.html` | Clarifications on overrides |
| `DESIGN.md`, `PLAN.md`, `docs/plans/phase-14.md` | What changed; decisions log; the plan and its Results |

Nothing under `crates/`.

## Steps, one commit each

1. `docs:` save this plan to `docs/plans/phase-14.md`. Baseline: `scripts/test-app.sh` (384 expected) and a Debug build.
2. `fix(app):` + tests: an unknown camera use never sets the format (finding 1).
3. `fix(app):` + tests: no preview without the lock unless the camera is known free (finding 1).
4. `fix(app):` + tests: replies from an earlier camera connection change nothing (finding 4).
5. `fix(app):` + tests: only a reply to the current request shows as the profile's buttons (finding 2).
6. `fix(app):` + tests: labels that can't overlap, compact when crowded (finding 3).
7. `fix(app):` + tests: dot targets that never overlap; hover cleared when the map changes under it.
8. `fix(app):` the no-render grid scrolls.
9. `fix(app):` + tests: the thumb wheel as the pair it is (finding 5).
10. `fix(app):` + tests: the hint claims ownership, not difference (finding 6).
11. `fix(app):` + tests: a saved hold-to-scroll change re-reads the map, and the reverse (finding 7).
12. `fix(app):` + tests: the mouse page's own tuck width, if the captures support it.
13. `fix(app):` + test: an unfinished curve drag is finished when its view goes away.
14. `fix(app):` an unfinished framing drag is saved when the window closes.
15. `test(app):` the new Debug states.
16. `docs:` the override clarifications.
17. Simplifier, an independent review of the whole Phase 14 diff against Phases 11 to 13, accessibility, `check_glass.py`; fixes as their own commits.
18. `docs:` DESIGN.md, PLAN.md, Results with the final report and the desk checklist. Cleanup sweep, mock agent stopped.

## Verification

- `scripts/test-app.sh` and a Debug build of scheme `MXBar` before anything changes and after every step. The test target doesn't compile the views, so both, every time.
- The Debug copy against the mock agent, in a visible Terminal window, with the real MX Master 4 render: 1500 × 895, 1060, 1000, 920, 919 and 720 × 540; settings shown, hidden and floating; dark and light.
- The Debug states window for what needs a click or a device: the crowded map at the smallest size, long shortcut names, per-app marks, a banner showing, no render with the settings open, the thumb wheel editor before and after, the three Format notes.
- Increase Contrast, Reduce Transparency and Reduce Motion by launch argument where the system allows it; otherwise listed for the desk. Keyboard order and VoiceOver labels from the code and the accessibility read, stated as such.
- Nothing that needs the camera, the light, the mouse or the KVM will be reported as passed.

## Checkpoint

Stop after the final review with the report the brief asks for: each finding's verdict, each fix with its files and commit, the tests added, final test and build results, what was and wasn't looked at, open hardware checks, known debt, a merge recommendation and a desk checklist. No merge, no push, no install unless you ask.
