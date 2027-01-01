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
