# Phase 13: the mouse page and its button map

Agreed 1 Jan 2027. The last of three phases that build the "First light" redesign (`docs/emmex-redesign/`): this one is the mouse page and its button map. It follows `docs/plans/phase-11.md` (the menu bar panel) and `docs/plans/phase-12.md` (the MX Brio inspector), whose checks at the desk are still to do.

## Context

Third and last phase of the "First light" redesign (`docs/emmex-redesign/`, "Mice" and "Phase 13 · Mouse editing scope"). Phases 11 and 12 are built and installed; neither has been seen on the real camera or light yet, and their desk checklists are at the ends of `docs/plans/phase-11.md` and `phase-12.md`. You asked to move on with Phase 12's checks noted.

Today the mouse page answers "what will this edit affect?" badly:

- The app whose buttons are being edited is chosen in a capsule **under** the map, with its explanation beside it.
- After choosing another app, the old app's buttons stay on screen, and editable, until the new ones arrive.
- Only the labels open a button's editor; the dots on the mouse do nothing.
- In an app's profile, the buttons it doesn't change are dimmed rather than said to be inherited.
- "Scrolling in Safari" sits as one more panel above panels that apply to every app, with nothing saying which is which.
- Below 920 pt wide the settings float over the right half of the map.

Views only, plus one computed property and a Debug stand-in on `ButtonsModel`. Nothing under `crates/` changes; the render, its markers, the action catalogue, the shortcut recorder, app switching (`AppScrollModel`) and every write path stay as they are. No Actions Ring, no new device.

Branch `feat/emmex-redesign`, 35 commits ahead of `master`, nothing pushed. The uncommitted `CLAUDE.md` edit stays out of every commit.

## What you'll see

```
 Buttons                          Editing  [ Safari ▾ ]     ┌──────────────────────────┐
                                                            │ Scrolling in Safari      │
 ┌ Gesture button ┐        ╭────────╮   ┌ Middle button ┐   │  Scroll speed  Same as… ▾│
 │ Show Desktop   │──●     │ (the   │ ●─│ Middle click  │   │  Smooth             Off ▾│
 └────────────────┘        │  real  │   └───────────────┘   │  Scroll wheel     Smart ▾│
 ┌ Back ──────────┐        │ render)│   ┌ Thumb wheel ──┐   │                          │
 │ ⌘T             │──●     │        │ ●─│ ↑ Scroll left │   │ All Apps                 │
 │ Safari only    │        ╰────────╯   │ ↓ Scroll right│   │  Tracking speed 1600 DPI │
 └────────────────┘                     └───────────────┘   │  ━━━━━━━●━━━━━━━━━━━━━━  │
                                                            │  Presets   800 1600 2400 │
   Click a button on the mouse, or its label, to change it. │ ▸ Scrolling         1.0× │
                                                            │ ▸ Wheel & Panel    Smart │
                                                            │ ▸ Advanced               │
                                                            └──────────────────────────┘
```

**Above the map.** A "Buttons" heading at the leading side and, at the trailing side, "Editing" with a menu: All Apps, every app with buttons or scrolling of its own, Add App…, and Remove for the open app (still confirmed). It's today's menu, moved; the capsule under the map goes, and the map gets its room. A long app name truncates, with the whole name in help and for VoiceOver. The menu stays in reach while buttons are being read.

**The map.** The mouse's own render stays the centre, from the cache, with the bridge's own markers. Nothing from the study's illustration or coordinates is used. The card grid remains only for a render that can't be loaded.

- **Dots are clickable.** Each dot gets a round target as large as fits without reaching its neighbour, for the pointer only. It opens the same editor as its label, anchored to the label. Hovering a dot or a label lights the line, the dot and the label together; so does keyboard focus on the label. Lines stay inert.
- **One button per control** for the keyboard and VoiceOver: the label. Escape closes the editor and focus goes back to the label.
- **No stale buttons.** Choosing another app closes any open editor and shows a spinner until that app's buttons arrive (or Try Again if the read fails). Buttons are only editable when they belong to the app named in the menu.
- **Overrides in words.** In an app's profile every action is in full-strength text. A button the app changes carries "Safari only" under it; the rest simply show what All Apps does. No dimming.
- **One line under the map:** "Click a button on the mouse, or its label, to change it." In an app: "Buttons marked "Safari only" differ from All Apps."

**The editor** is titled "Back · Safari" (just "Back" in All Apps). In an app it shows the press (or the thumb wheel's two turns) to override, and says what still follows All Apps (a hold, swipes). "Same as All Apps" removes the app's override; "Reset to Default" resets the All Apps mapping; removing the app's profile stays in the Editing menu. The shortcut recorder and what each button can do are untouched.

**The settings column** becomes one glass inspector, as on the MX Brio page:

| Group | Content |
|---|---|
| **Scrolling in Safari** (MX Master 4, app open) | Today's three rows and "Same as All Apps" choices; note: "In effect while Safari is in front and Emmex is running." |
| **All Apps** | Tracking speed (typing a DPI, presets with their limit and right-click Remove) or Pointer speed, always open. Then three disclosures, each closed until opened and remembered: **Scrolling** ("1.0×"), **Wheel & Panel** ("Smart", "Ratchet" or "Free spin"; "Wheel" on a mouse with no panel), **Advanced** (no summary). |

Rows a mouse doesn't have stay absent; a sleeping mouse still dims what only the hardware can change; resets, deferred writes and spinners are as today.

**Below 920 pt** the mouse's settings start tucked away, so the map has the whole stage. The toolbar button, ⌃⌘I and the View menu open them over the map for the moment; labels and dots under them can't be reached until they're closed. This doesn't change your saved choice for wide windows, and the camera's page is unaffected.

**A mouse that's away** keeps today's page: its dimmed render and one line, no heading, no menu, no settings.

## Decisions I've made (say if you'd rather otherwise)

1. **One glass inspector on the mouse page too**, replacing its separate panels. This finishes what Phase 12 started; after it no page has separate panels.
2. **"All Apps" is the group's title and the pointer rows lead it**, with no "Pointer" title of their own, so there's one heading per scope instead of two headings in a row.
3. **Scrolling and Wheel & Panel start closed**, as drawn, each with a one-word summary. They were always open before. Open one and it stays open.
4. **"Safari only"**, in the accent colour under the action, replaces "Only in Safari" and the dimming.
5. **The dots aren't keyboard stops**: the label is the one button per control, so Tab doesn't visit each control twice.
6. **Narrow windows tuck the settings away on a mouse page only**, and only for the moment.
7. The MX Anywhere 3S gets all of this through the same views when its tab is shown again; it has no app scrolling group.

## Files

| File | Change |
|---|---|
| `app/MXBar/ButtonScope.swift` (new, pure, in the test target) | `BindingsPanel.showing(_ app:)` (the panel only if it's for that app). `ControlSummary`: what a callout says for a control in a scope (moved out of `ButtonMap`'s private `summary`, `SummaryPart`): the actions, whether it's the app's own, the spoken text, the editor's title. |
| `app/MXBar/ButtonMapLayout.swift` (new, pure, in the test target) | Today's private `Layout` and `Leader` geometry from `ButtonMap.swift`, unchanged, plus `targetRadius(for:)`: half the distance to the nearest marker less a point, between 6 and 18 pt. And which callouts lie under `widthUnderPanels`. |
| `app/MXBar/MouseSettingsSummary.swift` (new, pure, in the test target) | `PointerPanel.scrollingSummary`, `.wheelSummary`, `.wheelTitle`; `nil` when there's nothing true to say. Reuses `speedMultiplier` and `WheelMode`. |
| `app/MXBar/ButtonsModel.swift` | `var shownPanel: BindingsPanel?` (`panel?.showing(app)`). Bridge made optional with a `#if DEBUG standIn(...)`, as `CameraModel` got in Phase 12, so the Debug states window can show a map without an agent. |
| `app/MXBar/ButtonMap.swift` | Uses `shownPanel`; dot targets; shared hover/focus highlight; `@FocusState` returned to the label when the editor closes; `editing` cleared when `buttons.app` changes; covered callouts out of reach. Callout text per decision 4. `ActionInspector`: title, inherited rows. `AppProfileBar` becomes `EditingMenu` (same menu, ordering, Add App, confirmed removal; regular-size glass button, truncating label). |
| `app/MXBar/MousePanelView.swift` | Stage = heading row (`clearOfPanels()`), map or spinner or Try Again, hint line. No bottom bar. Settings as groups: `AppScrollGroup`, `AllAppsGroup` (pointer rows + three disclosures). Uses the scaffold's inspector form. |
| `app/MXBar/DesignKit.swift` | `SettingsDisclosure(title:summary:isExpanded:)`: a disclosure row without glass of its own (chevron, title, summary at the trailing side, rows fading in; visible focus ring). Replaces `DisclosureCard`. |
| `app/MXBar/StageLayout.swift` | The rule for which panels show takes the saved choice, whether the page tucks when narrow, and the momentary "open while narrow"; toggling changes the one that applies. |
| `app/MXBar/StageScaffold.swift`, `PanelColumn.swift`, `MainWindow.swift`, `MXBarApp.swift` | `InspectorColumn`'s header becomes optional. The scaffold and `PanelsToggle` share the momentary state (one small observable for the window), reset when the window is wide again. `PanelColumn` and the separate-panels form are removed once nothing uses them. |
| `app/MXBar/MousePreviews.swift` (new, `#if DEBUG`) + `MenuPanelPreviews.swift` | States Q (map: All Apps, an app with an override, an app with none, editor open, reading, no render, narrow and covered) and R (settings: All Apps, app open, each disclosure open, asleep, being read) for the Debug states window, with a stand-in model and a drawn placeholder mouse. |
| `app/MXBar.xcodeproj/project.pbxproj` | Hand edit: the three pure files into the test target's exceptions. |
| `app/MXBarTests/` | `ButtonScopeTests`, `ButtonMapLayoutTests`, `MouseSettingsSummaryTests` (new); additions to `StageLayoutTests`. |
| `DESIGN.md`, `PLAN.md`, `docs/plans/phase-13.md` | Mouse page layout, Bottom Bar (apps capsule gone), the button map's component entry, Disclosure; decisions log; the plan saved before code and Results at the end. |

## Steps, one commit each

1. `docs:` save this plan to `docs/plans/phase-13.md`. Baseline `scripts/test-app.sh` (324 expected).
2. `refactor(app):` + tests: move the map's geometry and the callouts' summaries into the two pure files. No visual change.
3. `fix(app):` + tests: only show and edit buttons that belong to the app named; close the editor when the app changes.
4. `feat(app):` the heading and the Editing menu above the map; the capsule under it goes.
5. `feat(app):` + tests: clickable dots; hover and focus shared by dot, line and label; focus back to the label.
6. `feat(app):` overrides in words; the editor's title and inherited rows; the line under the map.
7. `feat(app):` `SettingsDisclosure` and the summaries, with tests.
8. `feat(app):` the mouse's settings as one inspector: the app's scrolling, then All Apps.
9. `feat(app):` + tests: tuck the mouse's settings away below 920 pt, opened for the moment by the toggle.
10. `test(app):` map and settings states in the Debug states window.
11. `refactor(app):` remove what nothing uses any more (`PanelColumn`, `DisclosureCard`, the separate-panels form).
12. Simplifier, independent review, accessibility, `check_glass.py`; fixes as their own commits.
13. `docs:` DESIGN.md, PLAN.md, Results. `scripts/install.sh` from the branch. Cleanup sweep, mock agent stopped.

## Verification

- `scripts/test-app.sh` before and after, counts recorded. Debug build through Xcode's build tool after each step.
- The real mouse page in the Debug copy against the mock agent (already running in its Terminal window): every dot against the real MX Master 4 render at 1500 × 895, 920, 919 and 720 × 540, panels shown and hidden, dark and light.
- The Debug states window (Q, R) for what needs a click to reach: an app with an override, the open editor, a covered map, a sleeping mouse.
- Read in review: choosing an app to edit applies nothing (only `AppScrollModel`'s frontmost-app path applies a profile); no write happens from opening or closing an editor or a disclosure.
- Not checkable by me, listed in Results for the desk: clicks on each dot and label on the real mouse; focus returning on Escape; VoiceOver; a saved app, a scroll-only app and a new app on your real config; the mouse asleep; the receiver gone on a KVM switch; frontmost-app scrolling still following.

## Checkpoint

Installed build, then stop. This is the last phase, so the checkpoint is also where the whole redesign waits for your approval before any merge into `master`.

## Results

Built 1 Jan 2027 on `feat/emmex-redesign`, in 26 commits after the plan. Nothing under `crates/` changed.

### Checks

- `scripts/test-app.sh`: 324 tests before, **384 in 48 suites** after, all passing. The new ones cover the rules that can be wrong without anyone seeing: which app's buttons show, what a callout and the editor say, where dots can be clicked, what a closed group says, and when the settings tuck away.
- Debug build through Xcode's build tool after every step; the last one succeeded.
- `check_glass.py --target 27.0` on each changed view file: no errors or warnings. One note in `DesignKit.swift` about a text field style, older than this phase. The linter itself crashes on `PanelColumn.swift`, as it did in Phase 12.
- **The real page**, in the Debug copy against the mock agent, with the real MX Master 4 render: 1500 × 895 in dark and light, with the settings shown and hidden; 920 wide (settings beside the map); 919 and 720 × 540 (settings tucked away). Every dot sits on its button at each size.
- **The Debug states window** (`MXBAR_GALLERY=Q,R`) for what needs a click or a device to reach: an app with buttons of its own, an app with none, a long app name, reading, a failed read, no render, narrow, narrow with the settings over the map (and with a long name), the four editors, and the settings with everything open, with the mouse asleep, for a mouse with no panel, being read, and in light.

### Review

The simplifier removed repetition in eight files with no change in behaviour (one text for an action, one label for a speed, one scaffold initialiser).

An independent read of the whole phase found every settings row still there with the same call behind it, no write from opening an editor, a disclosure or the Editing menu, and nothing changed under `crates/`. It found these, all fixed, each in its own commit:

- **The editor described an app's override the wrong way round.** It said a button's hold and swipes "follow All Apps" after an app sets its own press. The agent does the opposite: an app's own press replaces the whole button in that app. `master` already said "Holds and gestures follow All Apps"; this phase had turned it into a list. Now the list is empty once an app has its own press, and a button with a hold, swipes or hold-to-scroll says what a press chosen there costs: "A press chosen here replaces the whole button in Safari: its hold won't work there." Read from the agent's code and documents, not tried on a mouse.
- A dot in view could open an editor whose label was under the settings. A dot is now out of reach with its label, and an open editor closes when the settings come over the map.
- Settings opened "for the moment" in a narrow window stayed open through a change of tab, the mouse going away, and the window closing. Each now puts them away.
- After choosing an app, a failed read of its buttons was no longer retried on its own. It is again.
- Closing an editor with a click elsewhere pulled keyboard focus back to the label. Focus now returns only for an editor opened from the keyboard.
- A long app name could push the Editing menu under the settings in the narrowest window. The word "Editing" and then the heading give way first.
- Smaller: "Turn that off in the Scrolling panel" named a panel that no longer exists; the scrolling note had gained a rule above it; the no-render grid could sit under the settings.

The accessibility read (from the code, not with VoiceOver running) led to: the hint line, "Editing" and the editor's explanations at full strength, since secondary fell short in the light appearance; DPI presets that say "1600 DPI" and can be removed without a right-click (VoiceOver's actions menu); spinners that say "Saving"; editor rows that no longer read their name twice; the editor's title as a heading; callouts read down one column and then the other; a callout's whole text in its help; and room for the focus ring on a disclosure's title.

### Differences from the plan

- **The wheel's summary says "Clicks", "Smart" or "Spins"**, the names the wheel's own control uses, not "Ratchet" and "Free spin".
- **The editor no longer promises that holds and swipes follow All Apps** (see Review). The plan had it the old way.
- **"Safari only" also shows on a thumb wheel** the app changes either way of.
- **The hint line and "Editing" are at full strength**, not secondary.
- **Settings opened over a narrow map close on more than a resize** (see Review).
- `MouseStage` and `MouseSettings` are views of their own, so the Debug states can show them without an agent.

### For the owner to judge

- One glass inspector on the mouse page, with Scrolling and Wheel & Panel closed until opened (decisions 1 and 3).
- At exactly 920 pt wide the settings sit beside the map and the map is small. Tucking them away could start wider.
- "Safari only" in the accent colour under an action. With a graphite accent it is grey.
- A press chosen for an app costing that button's hold and swipes there. It's the agent's rule; the page now says so, but it may be a surprise on the gesture button.
- Tab visits the callouts down the left column, then the right. The dots aren't stops.
- Escape doesn't close settings opened over a narrow map; the toggle does.

### At the desk

None of this could be checked without the mouse in hand.

- [ ] Click each dot on the mouse and each label: the same editor opens, anchored to the label, and the line, dot and label light together under the pointer.
- [ ] Change a button in All Apps and see it on the mouse; Reset to Default.
- [ ] Editing › Safari (or any app with buttons of its own): "Safari only" on the right buttons; change one, then Same as All Apps.
- [ ] On a button with a hold or swipes, give an app its own press: the editor says what that costs, and on the mouse the hold or swipes stop in that app and work elsewhere. Same as All Apps brings them back.
- [ ] Choose another app in Editing: a spinner, then that app's buttons, never the last app's. An app with scrolling only; Add App…; Remove, with its confirmation.
- [ ] Choosing an app to edit changes nothing on the mouse; scrolling still follows the app in front.
- [ ] The settings: each disclosure opens, stays open next launch, and its closed summary matches (scroll speed, the wheel's mode). Tracking speed, typing a DPI, a preset, adding and removing one.
- [ ] Narrow the window past 920 pt: the settings tuck away. ⌃⌘I opens them over the map, and labels under them can't be clicked. Change tab and come back, or close and reopen the window: tucked away again. Widen: your saved choice is as it was.
- [ ] Keyboard: Tab through the labels, Return opens an editor, Escape closes it and focus is back on the label. With the pointer: close an editor by clicking elsewhere and the old label isn't left lit.
- [ ] VoiceOver: each label read once ("Back: Browser Back, Safari only"), the editor's title, a DPI preset's Remove action, a closed disclosure's summary.
- [ ] The mouse asleep: the rows only the hardware can change are dimmed; the rest work.
- [ ] KVM away and back: the away page (dimmed render, one line), then the map again without a stale app's buttons.
- [ ] Light appearance, Increase Contrast and Reduce Transparency on the real page.

The Phase 11 and Phase 12 desk checks (at the ends of `phase-11.md` and `phase-12.md`) are still open too.
