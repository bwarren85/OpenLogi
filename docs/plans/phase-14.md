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

## Results

Built 2 Jan 2027 on `feat/emmex-redesign`, in 24 commits after the plan. Nothing under `crates/` changed. Not merged, not pushed, not installed.

### The findings

All seven of the review's findings held when checked against the code. None was rejected.

| # | Finding | Verdict | Fix | Commit |
|---|---|---|---|---|
| 1 | Camera format set when "in use elsewhere" can't be read | Confirmed; older than the redesign | A three-way answer (free, in use, can't tell), asked up to 8 times over 2 s on the preview's own queue. The format is set only for a camera known to be free, or a resolution just picked | `3d5fbcbd` |
| 1 | The same, through a failed configuration lock | Confirmed (the review only hinted at it) | Without the lock the preview starts only on a camera known to be free; otherwise it says why, keeps the resolutions on show and offers Try Again | `4018ce48`, `aed60990` |
| 2 | Stale button assignments after switching apps quickly | Confirmed; partly older | Only a reply to a read made since the profile was chosen is shown. A late failed read says nothing; a late failed change still does | `02648b77` |
| 3 | Labels overlap in short windows | Confirmed: 47 pt of overlap with three gesture buttons at the smallest map, 112 pt with four | A crowded column shortens its gesture labels ("and 4 swipes"); the placing rule can no longer stack labels | `cdec3b7c` |
| 4 | Camera settings from the last connection survive a disconnect | Confirmed; older | Replies from an earlier connection change nothing. A camera reported under a new id counts as a new connection | `6e19a004`, `1c58a2fb` |
| 5 | Thumb wheel: one turn can't follow All Apps; tests described a state the bridge never returns | Confirmed | The page and the editor describe the pair the bridge saves. The two tests are replaced. The bridge is unchanged | `cbfa8e88` |
| 6 | "Safari only … differ from All Apps" isn't always true | Confirmed | "Buttons marked “Safari only” have their own setting in Safari." | `2c40f05b` |
| 7 | Hold-to-scroll changes leave the button map stale | Confirmed, latent (only the hidden MX Anywhere 3S has the setting) | Each model reads again after a change made through the other | `6e53b27d`, `38844eb2` |

Also from the phase's own audit and the brief's other sections:

| What | Fix | Commit |
|---|---|---|
| A lit button stayed lit when the settings came over the map or the map changed size | Cleared | `20370089` |
| With no render, seven cards didn't fit the smallest window and nothing scrolled | The list scrolls when it doesn't fit | `c97126db` |
| The mouse had 124 pt beside its settings at 920 pt | A mouse's page tucks its settings away below 1060 pt; the camera's stays at 920 | `4b166bf7` |
| A curve drag still held when its view went away was never saved | Saved as if let go, with one undo step (*corrected below, 1*) | `c0e89928`, `bf6e357d` |
| A framing drag still held when the window closed was never saved | Saved, as changing tab already did | `a33f2954` |
| The refusal message for an app's hold said holds "stay in All Apps" | Reworded | `f37d3a69` |
| The redesign documents said an app's holds and gestures follow All Apps | Dated corrections in `HANDOVER.md` and `CHECKS.md`; the study's line corrected | `89b61f36` |
| A click target could, at sizes no window reaches, overlap its neighbour's | Capped at half the distance; the test that asserted the overlap replaced | `434839e1` |
| Debug states for the crowded map, the list under the settings and three widths | Added | `ef140b03`, `4b166bf7` |
| Simplifier | One `guard` folded, test names | `b095e856` |

### Checks

- `scripts/test-app.sh`: 384 tests before, **458 in 54 suites** after, all passing on the final tree.
- Debug build of scheme `MXBar` through Xcode's build tool before anything changed and after every step; the last one succeeded.
- `check_glass.py --target 27.0` on each changed view file: no errors or warnings.
- One test older than this phase, `AppScrollModelTests.aMouseThatReturnsMidGameGetsTheAppsWheelModeAgain`, failed once in a run that took 39 s while Xcode was building, and passed on every other run. It waits up to 2 s on a timer; nothing in this phase touches it.

### Tests added

- `CameraUseTests` (13): a camera that can't be read stays "can't tell" and is never rounded to free; one listed a moment later is read; "in use" is confirmed before it's believed; a superseded start stops asking; only a known-free camera, or a pick, has its format set; without the lock only a free camera starts; the refusal says only what is known.
- `CameraSettingsStateTests` (14): a reply from a connection that has ended changes nothing, whichever order it and the new read arrive in; the new read failing leaves no panel from before; the same camera reported again is not news; a new id with no gap is a new connection.
- `ButtonsStateTests` (18): Safari, Mail, Safari shows nothing until Safari's new read answers; a late answer to a change never shows; a failed new read leaves nothing to edit and so Try Again; a late failed read says nothing; a failed change still shows after a switch; removing the open app; the mouse going and coming back mid-read; the busy count.
- `ButtonMapCrowdingTests` and `ButtonMapLabelTests` (11): with the real MX Master 4 markers, every mix of gesture buttons at four map sizes and four label heights never overlaps or leaves the map; a column that fits keeps its labels whole; only the crowded column shortens; click targets never meet at any size the window allows.
- `ButtonScopeTests` and `ButtonsHintTests` (+6; *corrected below, 2*): the thumb wheel as a pair, before and after; a half-set wheel shows All Apps' action; an override identical to All Apps is still the app's own and the hint claims no difference.
- `StageLayoutTests` (+5; *corrected below, 2*): each page's own narrow width; only crossing the tucking page's width puts its settings away.
- `LightCurveHistoryTests` (+4): a drag whose view goes away is saved as one step; finishing twice, or letting go afterwards, adds none (*corrected below, 1*).
- `HoldToScrollLinkTests` (5): which change asks for a read, and that a read never does.

### What was looked at

In the Debug copy's states window, dark appearance: the crowded map at 720 × 540 (four short labels, none touching) and at 1180 × 760 (full labels); the no-render list at 720 × 540 with the settings over it (inside its area, clipped to scroll); the map at 920, 1000 and 1060 pt before and after the breakpoint moved; the three Format notes, with the Frame section in light appearance; the four editors, with the thumb wheel's line and the cost of a press; Safari's map with the new hint.

On the real page, against the mock agent in a visible Terminal window, with the real MX Master 4 render: 1000 × 700 (settings tucked, mouse whole) and 1060 × 700 (settings beside, mouse full size); the camera's page at 1000 × 700 (settings beside, as before).

### What wasn't

- Nothing with the camera streaming, the key light, the real mouse or the KVM. No hardware check is claimed.
- Increase Contrast, Reduce Transparency and Reduce Motion: not run. The phase adds no material and no animation.
- Keyboard order and VoiceOver: read from the code only. A shortened label keeps its full text in its accessibility label and help.
- The refused preview's message and Try Again, the thumb wheel editor's line before a turn is chosen, the list actually scrolling, and the mouse page's states in light appearance: covered by tests or by reading, not seen.
- The real page at 1500 × 895, 919 and 720 × 540, which the plan listed: not re-run; the states window covered the sizes that changed.

### Review

An independent read of the whole diff, from the commits, found one thing worth holding the merge for and four smaller ones. All five were checked against the code and fixed.

- **A curve drag still wasn't saved when another device's tab was chosen mid-drag.** The camera's page is hidden, not removed, so the new `onDisappear` hooks never fire there (`bf6e357d`).
- The refused preview dropped the camera's resolutions, said "busy in another app" when it only couldn't tell, and had no way back (`aed60990`).
- A Brio moved to another port between two scans is reported under a new id and never as gone, so it wasn't treated as a new connection (`1c58a2fb`).
- The hold-to-scroll link skipped a change that failed, though a failed change may have been saved (`38844eb2`).
- `crowdedDotsStayLargeEnoughToHit` asserted overlapping click targets at a size no window reaches (`434839e1`).

It found sound: no automatic path sets the format unless the camera reads as free; every return in the preview's start releases the lock once or hands it on; no order of replies shows a stale panel or leaves "working" on; the toggle and the pages agree on narrowness; the model link has no loop or retain cycle.

### Differences from the plan

- **Click targets.** The plan said the 6 pt minimum let targets overlap by half a point at the smallest render. That was wrong: with the real markers the closest pair is 13.5 pt apart there, and two 6 pt targets fit. The cap went in anyway, for renders with closer buttons, and the misleading test went.
- **The refused preview** gained Try Again and keeps the camera's resolutions on show. The plan had only the message.
- **The hold-to-scroll link** also reads after a failed change.
- **Verification** used the states window more and the real page less than the plan said (see above).

### Known debt

- A label's height is estimated from its text's length. One of 22 characters or fewer that is still wider than about 150 pt would wrap onto a line it wasn't given room for. Older than this phase.
- With no render, resizing across the point where the cards start to scroll may close an open editor.
- A refused preview doesn't try again by itself when the other app lets go; Try Again does.
- When CoreMediaIO can't say who has the camera, the start takes up to 1.75 s longer, out of the 5 s a new loading picture waits for.
- The wiring of the hold-to-scroll link in `AgentModel`, and the order of lock and session in the preview's start, have no unit test: both need the bridge or AVFoundation.
- Whether a system slider in the camera's Image section reports its end when its view is removed mid-drag isn't known from reading. It's on the desk list.
- The one timing-dependent scrolling test above.
- Letting one turn of an app's thumb wheel follow All Apps would need the bridge to store the turns separately. Not done; a product decision.

### A side effect to know about

The Debug copy's bridge looks for the real MX Brio whether or not the mock agent is running, and on first sight of it writes the dev profile's saved camera settings to it, with HDR off (`camera::reapply`). In the last Debug launch of this phase the camera's page showed the Brio connected, so that write happened at least once; earlier launches may have done the same (*corrected below, 3*). No preview started in the Debug copy (it has no Camera access, and the page said so), and the installed app's saved settings weren't touched.

The Debug copy also runs its own key light model. If the Brio was streaming to another app while a Debug copy was open and the dongle was plugged in, it would have sent the light its own levels. I can't tell whether that happened.

If the picture's framing or image settings look different, choosing the profile again in the installed Emmex, or switching the KVM away and back, puts the saved settings back.

### Recommendation

Ready to merge once the three camera checks at the top of the desk list pass. The code, the tests and the build are in order, and every finding is fixed and covered (*corrected below, 4*); but the most serious fix (the camera's format while another app is using it, across a KVM switch) has only been tested with a stand-in for CoreMediaIO, never on the Brio. Nothing else needs to hold the merge.

### At the desk

Install this branch first (`scripts/install.sh`, with your say-so), and quit Logi Options+.

Camera and KVM:
- [ ] With FaceTime or Zoom showing the Brio at a resolution different from Emmex's saved one, open Emmex's camera page: the other app's picture doesn't change, and the Format note says the preview kept its resolution.
- [ ] Keep that call running, switch the KVM away and back, and open the camera page again as soon as the camera returns: still no change in the other app. If the note says Emmex couldn't tell, that's the fix at work. Then pick a resolution: it changes in both.
- [ ] With no other app using the camera, open the page: the preview starts at your saved resolution within a second or two, as before.
- [ ] Switch the KVM away and back with the camera page open: the settings empty, then fill again; no values from before the switch, no error left behind.
- [ ] Drag the picture to reframe and press ⌘W before letting go; reopen and switch the KVM away and back: the framing you dragged to is the one that returns.
- [ ] Drag a slider in the Image section and press ⌘W before letting go; reopen: note whether the value stuck. (Unknown; tell me what happens.)

Key light:
- [ ] In Light, drag a point of the curve and, still holding, press ⌘1; come back: the curve is as you left it, Edit › Undo says Undo Move Point, and it survives a relaunch. The same with a point's brightness slider and Escape.

MX Master 4:
- [ ] Editing › Safari, change a button, at once choose another app and then Safari again: a spinner, then Safari's buttons with the change, never the old ones.
- [ ] Give three or four buttons on the thumb side gestures and make the window as small as it goes: the labels shorten to "and 4 swipes", none overlap, each still opens its editor, and hovering one shows all of it.
- [ ] Narrow the window past 1060 pt: the settings tuck away and the mouse stays large. ⌃⌘I opens them over the map; widening past 1060 pt brings back your saved choice. On the camera's page the same width keeps its settings beside the picture.
- [ ] Editing › an app, thumb wheel: the editor says a turn chosen there gives the app its own wheel; choose one, and both turns show as the app's.
- [ ] VoiceOver on a shortened label: it reads the press and every swipe.

The Phase 11, 12 and 13 desk checks (at the ends of their plans) are still open too. In Phase 13's list, "past 920 pt" is now 1060 pt.

## Corrections, 2 Jan 2027 (Phase 14.1)

A second review checked these Results. They're left as written, with these corrections. The fixes, and the desk checklist that replaces this one for the merge, are in `docs/plans/phase-14-1.md`.

1. **One undo step was not always true.** With a point held on the chart, Escape saved the drag there and then; moving on began a second one, so one drag could make two steps and Undo went back to the middle of it. `lettingGoAfterTheDragWasFinishedForItAddsNoStep` let go without moving on, so it couldn't see this. Fixed in 14.1.
2. **The counts.** Net of the tests replaced, `ButtonScopeTests.swift` gained 5 and `StageLayoutTests.swift` 4, not 6 and 5. The total is right: 384 before, 458 after.
3. **The Debug copy's write.** The page showing the Brio connected shows that putting the saved settings back was *attempted*. Nothing recorded whether the camera accepted them.
4. **"Every finding is fixed and covered" was too strong.** The camera could still become busy between being read as free and having its format set, and a start without the lock had the same gap; the hold-to-scroll link missed a change made during the first read; the refused preview left an empty frame-rate menu and a note about a preview that wasn't showing; and a framing drag could be saved to a camera that had replaced the one it began on. Several tests didn't prove what their names said. All are dealt with in 14.1.
