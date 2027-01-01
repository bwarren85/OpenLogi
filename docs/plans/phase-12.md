# Phase 12: the MX Brio inspector

## Context

Second phase of the "First light" redesign (`docs/emmex-redesign/`). Phase 11 (menu bar panel) was signed off on 1 Jan 2027 away from the desk; its checks on the real camera and light are listed at the end of `docs/plans/phase-11.md` and are still to do. Anything they turn up is fixed on this branch.

Today the MX Brio page's settings are five separate glass panels in one long scrolling column: Framing, Lighting, Exposure, Colour, Focus. The light's levels sit at the bottom of the Lighting panel, under the curve. The redesign replaces the column with **one inspector with three sections, Frame, Light and Image**, chosen with a native segmented control that stays in reach, and leads Light with the two levels, where someone coming from the menu bar panel expects them.

Views only. The camera session, the preview, format rules, profiles, the light's automation and transport, the bridge and the agent are not changed. Nothing under `crates/` changes.

Branch `feat/emmex-redesign`, 16 commits ahead of `master`, nothing pushed. The uncommitted `CLAUDE.md` edit stays out of every commit.

## What you'll see

```
┌───────────────────────────────┐   one glass surface, 360 pt wide,
│ [ Frame │ Light │ Image ]     │   the column's full height;
│───────────────────────────────│   the picker stays put,
│ Key light                     │   the section scrolls under it
│ Brightness        Auto   68%  │
│ ▓▓▓▓▓▓▓▓▓▓▓▓▓▓░░░░░░          │
│ Temperature       Auto 4600 K │
│ ▓▓▓▓▓▓▓░░░░░░░░░░░░░          │
│ Turn on with the camera   (●) │
│ Through the day         ↶  ＋ │
│ ╭─ chart ───────────────────╮ │
│ Light at 07:12                │   only with a point selected
│ 30 min after sunrise   ⌃⌄  🗑 │
│ Click a point…   Reset Curve… │
└───────────────────────────────┘
```

| Section | Content, in order |
|---|---|
| **Frame** | *Framing*: field of view, zoom, pan, tilt, Reset Framing, the drag-and-scroll hint and the 4K warning. *Format*: resolution, frame rate, the other-apps note, the slow-link note. Format works before the camera's settings are read, as today. |
| **Light** | *Key light*: the two levels with Auto / Use Auto and the line under them (or the no-dongle note). Turn on with the camera. *Through the day*: Undo, Add, chart, the point editor or the hint, Reset Curve. |
| **Image** | *Exposure*: exposure, gain, low-light compensation, anti-flicker. *Colour*. *Focus*. Automatic modes, dependent disabling and rows the camera lacks behave as today. |

- **The point editor is titled with its time**, "Light at 07:12", with its place ("30 min after sunrise") under it, so its sliders can't be taken for the levels now.
- **Which section shows** (rule in one tested value):
  - Frame on the first visit; your choice is kept for the window and never saved.
  - Camera away: Light only. The picker stays in place, dimmed, on Light, so the inspector doesn't jump on every KVM switch. The stage already says why there's no picture.
  - Camera back: your earlier section returns, unless you edited the light or picked a point while it was away; then Light stays.
  - Light is available while the camera's settings are still being read.
- **A selected point and Undo survive** a section change and hiding the panels (today hiding the panels forgets the point).
- **Bottom bar:** with a saved profile of your own selected, a line under the bar says "Camera changes save to Desk". Nothing for built-in profiles or Custom. Its room is kept whenever you have a profile of your own, so switching profiles never resizes the picture. Long names truncate, with the full name in help and for VoiceOver.

## Decisions I've made (say if you'd rather otherwise)

1. **One full-height glass surface, not five panels.** This reverses the separate panels you approved in Phase 10, as the overall plan said it would. It is the first thing to look at in review. The mouse pages keep their separate panels until Phase 13.
2. **The section scrolls inside the glass**; the glass itself no longer scrolls under the toolbar. Groups inside are headings with hairlines; the point editor keeps its quiet fill. No glass inside glass.
3. **Picker dimmed rather than hidden** while the camera is away (above).
4. **Save line under the bar**, room reserved only when it can appear. It costs about 20 pt of picture height for people with their own profiles.
5. **⌘Z on Frame or Image still undoes the last curve change**, which isn't visible there. Left as it is: the Edit menu names the step ("Undo Move Point").
6. No new shortcuts, preferences or menu commands for sections.

## Files

| File | Change |
|---|---|
| `app/MXBar/InspectorSection.swift` (new, pure, in the test target) | `enum InspectorSection { frame, light, image }`. `struct InspectorChoice`: `requested`, `effective(hasCamera:)`, `choose(_:)`, `lightEdited(hasCamera:)`. `struct LightTouch` (curve, selected point, automation, hand-set brightness and temperature) with `isEdit(since:)`: a level going back to Auto on its own, as it does when the light turns off after the camera leaves, is not an edit. |
| `app/MXBar/CameraSaveTarget.swift` (new, pure, in the test target) | `extension CameraPanel`: `saveTarget: String?` (display name of the active profile when `builtin == false`, using `Profile.displayName` in `Formatting.swift`) and `hasOwnProfiles`. |
| `app/MXBar/PanelColumn.swift` | `InspectorColumn<Header, Content>`: one `glassEffect` surface, `ScrollView` body with the header pinned by `safeAreaBar(edge: .top)` (checked in Apple's docs; falls back to a `VStack` with a hairline if the edge effect looks wrong on glass). Same width, margins and `PanelColumnBounds` anchor, so `stillLightBehindPanels()` and the narrow-window dimming and gesture exclusion are untouched. |
| `app/MXBar/StageScaffold.swift` | A `panelHeader` slot, empty by default (so `MousePanelView` and `MainWindow` call sites don't change). A page that fills it gets `InspectorColumn`; others get today's `PanelColumn`. Stage, backdrop and bar untouched. |
| `app/MXBar/DesignKit.swift` | `SettingsGroup` = `SettingsCard` without the glass; `SettingsCard` becomes a group on `glassPanel()`. No visual change to mice. |
| `app/MXBar/CameraPanelView.swift` | Page holds `@State choice: InspectorChoice` and `@State selection: Int?`, and registers the window's undo manager with `light.curveHistory.use(_:)` (moved up from `ThroughTheDay`). Header = `Picker` (`.segmented`, labelled "Section"). Body = `FrameSection` (today's `FramingCard` + `StreamRows` as two groups), `LightSection`, `ImageSection` (today's three cards as groups). The reading and couldn't-be-read lines show in Frame and Image. `CameraStage`, `FramingGestures`, `ControlRow`, `ControlSlider`, `FovPicker`, `StreamRows` are reused as they are. |
| `app/MXBar/LightingCard.swift` → `LightSection.swift` (`git mv`) | Takes `selection` as a binding. Order: levels (`KeyLightLevels(isOnGlass: true)`, unchanged) first, then the switch, then the curve. Editor title. Clears a selection whose point is gone. |
| `app/MXBar/CameraBottomBar.swift` | The save line under the two groups. |
| `app/MXBar/CameraModel.swift` | `bridge` becomes optional and `run` returns early without one, so a stand-in camera can be shown in the Debug states window without touching a real one. The only non-view change. |
| `app/MXBar/MenuPanelPreviews.swift` (+ `InspectorPreviews.swift`, `#if DEBUG`) | Inspector states for the Debug states window (`MXBAR_GALLERY`): Frame (read, reading, unreadable, 4K warning, slow link, shared), Light (normal, by hand, Keep offer, point selected, no dongle), Image, camera away, a narrow window, light appearance; bottom bar with a long profile name. |
| `app/MXBar.xcodeproj/project.pbxproj` | Hand edit: the two new pure files into the test target's `membershipExceptions`. |
| `app/MXBarTests/InspectorSectionTests.swift`, `CameraSaveTargetTests.swift` (new) | The section rule's table (first visit, away, back, edited while away, light turning itself off while away, choice while reading) and the save line's (own profile, built-in, Custom, stale id). |
| `DESIGN.md`, `PLAN.md`, `docs/plans/phase-12.md` | Layout › main window and Panels and Cards gain the inspector; "Lighting Card" becomes "Light section"; Bottom Bar gains the save line. Phase 12 entry and decisions log. Plan saved before any code, Results written at the end. |

## Steps, one commit each

1. `docs:` save this plan to `docs/plans/phase-12.md`. Baseline `scripts/test-app.sh` (295 expected).
2. `refactor(app):` hold the curve's selected point and undo registration on the camera page. No visual change.
3. `feat(app):` + tests: `InspectorSection` and `InspectorChoice`.
4. `refactor(app):` `SettingsGroup` out of `SettingsCard`. No visual change.
5. `feat(app):` the header slot and `InspectorColumn`.
6. `feat(app):` the three sections on the camera page, with the picker.
7. `feat(app):` Light leads with the levels; the point editor is titled with its time.
8. `feat(app):` keep Light on return when it was edited while the camera was away.
9. `feat(app):` + tests: the bottom bar's save line.
10. `test(app):` inspector states in the Debug states window.
11. Simplifier, independent review, accessibility (VoiceOver, contrast, text size), `check_glass.py` per changed file; fixes as their own commits.
12. `docs:` DESIGN.md, PLAN.md, Results. `scripts/install.sh` from the branch. Cleanup sweep.

## Verification

- `scripts/test-app.sh` before and after, counts recorded. Debug build through Xcode's build tool after each step (typing `xcodebuild` directly is blocked by a hook here).
- Every inspector state looked at in the Debug states window, dark and light, at 1500 × 895, 920, 919 and 720 × 540 wide, panels shown and hidden. The window is visible, takes no keyboard, and is closed afterwards.
- The real page in the Debug copy: tonight the Brio is away from this Mac, so only the camera-away state (dimmed picker, Light) can be seen live. The Debug copy's saved light is off, so it sends nothing to the light.
- Navigation does nothing but navigate: no `onAppear`, `task` or binding getter in the sections calls a model mutator (read in review), and the stand-in light in the states window records what it is sent, so switching sections there must record nothing.
- Not checkable by me, listed in Results for the desk: Frame and Image against the real camera, a KVM cycle while a point is being edited, a shared call, the other app's format kept while sections change, scroll and drag feel, VoiceOver and keyboard live.

## Checkpoint

Installed build, then stop. Things to try: change sections; hide and show the panels with a point selected; ⌘Z and ⇧⌘Z across sections; switch the KVM away, edit the light, switch back; do the same without editing; pick a resolution during a call; select a profile of your own and a built-in one; narrow the window below 920 pt. Phase 13 starts only after your sign-off, with its own plan.

## Results

Built 1 Jan 2027, in the evening, with the MX Brio and the light's dongle away from this Mac (the owner was off the KVM). So nothing here was checked against the real camera or the real light: see "Not checked".

### Commits

After `39f38783` (this plan), in order:

| Commit | What |
|---|---|
| `1f5b940a` | The curve's selected point and its undo registration held by the camera page |
| `c6c3c076` | `InspectorSection` and `InspectorChoice`, with tests |
| `8a90ae81` | `SettingsGroup` split out of `SettingsCard` |
| `5b685d9b` | The scaffold's header slot and `InspectorColumn` |
| `dd2db3b8` | Frame, Light and Image on the camera page, with the picker |
| `4562ca70` | Light leads with the levels; the point editor is titled with its time |
| `860430bc` | Light stays when it was edited while the camera was away |
| `d462ab66` | Inspector states in the Debug states window |
| `b4cf93d3` | The save line under the bottom bar, with tests |
| `31f884cf` | Fix: rows stop at a hairline under the picker, not behind it |
| `749359ae` | Scrolled states in the Debug states window |
| `2a6a5fb6` | Simplifier's pass; the tests share one silent light |
| `ed47ff55` | Accessibility: a point's sliders say their time; the picture's hint names the Frame section |
| `5868af5a` | Review: Use Auto counts as an edit; edits count only while the camera's page is on show; Reset Curve… keeps the section |
| `0d9aa7a5` | Review: "a selection never outlives its point" as a tested value |
| `969ad12b` | Review: the save line's room kept across a reconnect; its help says resolution isn't in a profile |

The `docs:` commit that holds this section, `DESIGN.md` and `PLAN.md` follows them.

### Checks

- `scripts/test-app.sh`: 295 tests in 35 suites before the phase, **324 tests in 40 suites** after, all passing.
- Debug build through Xcode's build tool after every step: succeeded.
- `check_glass.py --target 27.0` on each changed view file: no errors or warnings. On `PanelColumn.swift` the linter itself stops with an error since `InspectorColumn` was added (it read the earlier file cleanly), so that file was checked by reading: one `glassEffect`, nothing glass inside it.
- Nothing under `crates/` changed. `CameraModel.swift` is the only file changed that isn't a view or a test: its bridge is optional so the Debug window can show a camera that isn't there.

### How it was looked at

- The Debug states window (`MXBAR_GALLERY=K`, `L`, `N`, `O`, `P`), one visible window, closed after each look: Light (Auto, set by hand, offering to keep, a point selected, no dongle, light appearance, scrolled to the end in dark and light), Frame (read, being read, unreadable, 4K with 65° and the slow-link and shared notes), Image (automatic, by hand, being read), camera away, and the bottom bar (own profile, a long name, built-in selected, no profiles of one's own).
- Changing section sends nothing: a state that changes section every second, with a stand-in light and camera that count what they're asked, read "Sent to the light: 2. Asked of the camera: 0." after one second and still after eight.
- The real page in the Debug copy, camera away and no dongle, at 1500 by 895, 919 by 700 and 760 by 560: one glass surface, the picker dimmed on Light, the stage's message centred in what the inspector leaves.

### Review

An independent read of the whole diff found no crash, no unwanted write to the camera or the light, and nothing about the stage's identity; the mouse pages are untouched. It found four gaps, all fixed: Use Auto pressed while the camera was away wasn't counted as an edit; an edit made from the menu bar panel while another device's page was showing was; the save line's room wasn't kept while the settings were read again after a reconnect; and the "Reset the curve?" question would vanish if the camera came back while it was open.

The accessibility read (from the code, not from VoiceOver running) led to two fixes: the point editor's sliders now say "At 10:00 am, 82 percent", since they share their names with the levels above them; and the picture's hint names the Frame section.

### Differences from the plan

- **The picker isn't pinned with `safeAreaBar`.** With it, rows showed through the picker as they scrolled under it, on glass. A fade hid them but flattened the point editor's quiet fill to black. So the picker sits above the scroll view, and a hairline appears under it once anything has scrolled past.
- **The picker keeps the system's width**, centred. The redesign drew it the inspector's full width.
- **The rule for "the light was edited" is sharper than planned:** a level going back to Auto counts unless the light went dark in the same moment, and nothing counts while the camera's page is out of sight. An edit made in the menu bar panel while the camera's page is showing does count.
- **The save line's room is also kept across a reconnect**, from what the last read found.
- No narrow-window state in the Debug window; the real page was looked at narrow.

### For the owner to judge

- One full-height glass surface in place of five panels (decision 1).
- The picker dimmed on Light while the camera is away, rather than hidden (decision 3).
- The save line costing about 20 pt of the picture's height when there are saved profiles (decision 4).
- The Undo, + and trash icons in the Light section are the system's grey on glass, as they were in the Lighting panel. If they look faint now that they sit beside a headline, they can be made primary.

### Signed off, with checks still to do

The owner moved on to Phase 13 on the evening of 1 Jan 2027 without looking the phase over: with the mock agent running there's no camera, so the page showed only "The camera isn't connected" and the Light section. (The Debug states window, which shows Frame and Image with a stand-in camera, came up empty the first time because it was asked for wrongly; it was reopened afterwards.) So this phase has been seen by its builder only, and nothing below has been seen on the real camera or light. It's for the desk, in the installed Emmex, which is this branch's build, along with Phase 11's list in `docs/plans/phase-11.md`. Whatever the checks turn up is fixed on this branch, and the four points under "For the owner to judge" above are still the owner's to decide.

At the desk:

- [ ] Frame against the real camera: field of view, zoom, pan, tilt, Reset Framing, drag and scroll on the picture, the 4K warning.
- [ ] Resolution and frame rate: picked before the settings finish reading; picked during a call in another app (its format must only change when you pick); the other-apps note.
- [ ] Image against the real camera: exposure and white balance going from automatic to by hand and back, rows that depend on them dimming, anti-flicker.
- [ ] The picture keeps running, without a flicker or a restart, through a change of section and through hiding and showing the panels (⌃⌘I).
- [ ] Light with the dongle in: the levels and Use Auto, the line under them, hold a level 10 s then Keep, Undo. That nothing is sent to the light by changing section.
- [ ] A point selected, then: change section and come back; hide and show the panels; ⌘Z and ⇧⌘Z from Frame and from Image.
- [ ] KVM away with Frame showing: the inspector goes to Light with the picker dimmed, and nothing jumps. Back without touching the light: Frame returns. Away again, move a point or a level, back: Light stays. Away with the light set by hand and "Turn on with the camera" on: the light goes dark after its wait, and Frame still returns.
- [ ] "Reset Curve…" asked while the camera is away, then the KVM switched back with the question still open.
- [ ] The save line: choose a saved profile of your own, then a built-in one; the picture must not change size. After a KVM switch the bar should come back at its full height at once.
- [ ] Scrolling: the hairline appearing under the picker, and a drag on a slider or a curve point inside the scrolling section not scrolling it.
- [ ] Keyboard and VoiceOver: Tab through each section; the picker read as "Section"; whether the dimmed picker's help ("Frame and Image come back with the camera") is spoken; Escape deselecting a point after a change of section (it needs focus back in the curve first).
- [ ] Below 920 pt wide with the live picture: the part under the inspector dimmed and its text readable.
- [ ] Light appearance, Increase Contrast and Reduce Transparency on the real page.
