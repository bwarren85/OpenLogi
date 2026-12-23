# Main window redesign: the Stage (Phase 10)

23 Dec 2026. Status: approved by the owner on 23 Dec 2026.

## Intent

MXBar's main window is a home page of device cards that pushes a device page. It works, but it barely uses the macOS 27 design: the toolbar's background and scroll edge effect are hidden, nothing in the window is glass, and the home page is an extra click in front of every setting.

The redesign makes the whole window the open device's **stage**. The device (a mouse's button map, or the camera's live picture) fills the window; its settings float over the trailing edge in glass panels; the devices themselves are tabs in the toolbar. The user chose this direction from mockups, over a sidebar layout and over a light refresh of today's structure, because it gives the picture and the mouse the most room and looks like a macOS 27 app.

Success is a window the user finds clearly better looking than today's, with nothing that works today lost.

## Goals

- One window shape for every device: toolbar tabs, stage, floating settings panels, a bottom bar for profiles.
- The camera's picture is always whole. Nothing crops it. Nothing covers it, except the settings panels in a window too narrow for both.
- The settings panels can be hidden to give the stage the whole window.
- Built for macOS 27 only, with the system's toolbar and glass wherever the system has a part for the job.

## Non-goals

- The menu bar panel, the floating preview and the Settings window don't change.
- No change to what any setting does, to the models, the bridge or the agent. This is layout and style.
- No new devices, settings or features. The key light still has no page, tab or panel of its own beyond the Lighting panel on the camera's stage.
- The black button callouts, the action inspector popover, the capsule sliders and the light curve chart keep their look.

## Anti-goals

- A window that crops the camera's picture, or draws controls over it in a window wide enough to avoid it.
- Toolbar items that shift sideways when a status changes.
- Glass on glass, or glass used as decoration on content.
- Hand-drawn copies of things the system toolbar provides.
- Moving light or colour behind a mouse's stage.

## Constraints

- `CLAUDE.md` hard rules stand: no upstream crate changes, key light rules, camera format rule, nothing hidden running.
- Deployment target rises from macOS 26.0 to macOS 27.0 (the user's decision). `CLAUDE.md`'s "Swift deployment target: macOS 26 (so it can run on a work Mac a version behind)" line is replaced. Consequence the user has accepted: MXBar no longer runs on a Mac still on macOS 26. With a 27.0 target no `#available` gates are needed for 27.0 APIs.
- `DeviceID.shown` is `[.master, .brio]` today; the MX Anywhere 3S is left out of the window until it's needed. The mockups showed three tabs to prove the layout. The build shows a tab per entry in `DeviceID.shown`, so two today, and three when `.anywhere` is added back with no other change.
- Use Context7 and Xcode's documentation search for the macOS 27 SwiftUI APIs, and run the liquid-glass skill's linter (`check_glass.py --target 27.0`) on changed files.
- Accessibility parity with today: every control labelled, the tabs announced as tabs, keyboard reachability, Reduce Motion and Reduce Transparency honoured (system glass adapts by itself; MXBar's own motion and backdrops must).

## Approaches

1. **System toolbar, custom stage (chosen).** The top row is the real window toolbar: the device tabs, the status, Settings and the panel toggle are toolbar items with the system's glass. Custom glass (`glassEffect`, in a `GlassEffectContainer`) is used only for the settings panels, the bottom bar and the banner. Existing page views are reshaped, not rewritten. Trade-off: the system decides the toolbar's exact metrics.
2. **Everything custom.** Hide the toolbar and draw the top row as custom glass. Exact control of positions, but MXBar would re-implement window dragging, full screen behaviour, keyboard and VoiceOver handling, and would miss future system refinements.
3. **System inspector.** Use `.inspector` for settings. Least code, but one full-height column that pushes content aside, not the separate floating glass panels the user chose.

The user took the recommendation: approach 1.

## The design

### Window anatomy

```
┌──────────────────────────────────────────────────────────────────────────┐
│ ● ● ●  [● MX Master 4 | ● MX Brio]              [82% ▮▮▮ Logi Bolt] [⚙] [◨]│  toolbar
│                    ( ⚠ MXBar Agent isn't running  [Start] )   ┌─────────┐ │  banner (only when needed)
│                                                               │ Pointer │ │
│        ┌─────┐                                                │  ...    │ │
│  [tag]─│     │─[tag]                                          ├─────────┤ │
│  [tag]─│mouse│─[tag]            the stage                     │Scrolling│ │  glass panels,
│  [tag]─│     │─[tag]                                          │  ...    │ │  scrolling
│        └─────┘                                                ├─────────┤ │
│                                                               │ Wheel…  │ │
│                    ( All Apps ⌄ )                             └─────────┘ │  bottom bar
└──────────────────────────────────────────────────────────────────────────┘
```

There is no home page and no navigation stack. The window always shows one device.

**What it opens on (the user's decision).** A fresh launch always opens on the first device in `DeviceID.shown`, the MX Master 4, unless a device was asked for explicitly (today's `AgentModel.launchPage`). While MXBar keeps running, reopening the window returns to the device it was left on, as today. The last device is not remembered across launches. The reason: the Brio's stage starts the live picture, and with "Turn on with the camera" on, the key light with it. Neither may start at login, or on a fresh launch, without the user choosing the Brio's tab. The menu bar panel's warning line opens the window on whichever device it was left on; the banner shows on every device, so there's no page to force.

### Toolbar

Leading to trailing, in the window toolbar, title removed:

- **Device tabs**, immediately after the window controls and never moved by anything else. One tab per `DeviceID.shown`: a status dot and the device's name. The dot is green when connected, red while the Brio is streaming, tertiary otherwise (today's `StatusDot` rules). A mouse MXBar can't reach keeps its tab, dimmed but selectable. Use a `Picker` with `.pickerStyle(.tabs)` if it can carry the dot; if the system control won't draw a coloured dot, the builder may substitute a small symbol or another system-glass tab treatment, keeping "tabs" semantics for VoiceOver.
- Flexible space.
- **Status**, anchored at the trailing side so a change in its width grows into the empty space and moves nothing else. It carries what the page header's status line did:
  - mouse, connected: battery percentage, the battery meter, the transport badge;
  - mouse, asleep / not found / waiting: the same words `status(of:)` and `MouseHeader` give today;
  - Brio, connected: red dot and "Live" or "In use by another app" when streaming, else "Connected over USB"; plus the active resolution and frame rate when the preview is running;
  - Brio, absent: "Not connected" ("Checking…" before the first scan).
  It's an information item, not a button, and one accessibility element.
- **Settings** (`SettingsLink`, gear).
- **Show/Hide Settings Panels** toggle (`sidebar.trailing`). Keyboard shortcut ⌃⌘I unless that collides with something in the app; also in the View menu.

⌘1, ⌘2 (and ⌘3 when there's a third) select a device. ⌘0 "All Devices" is removed. The window's menu commands otherwise stay.

### Banner

One glass capsule centred under the toolbar, over the stage's area (centred in the space not taken by the settings panels). The stage's content moves down to make room, so the banner doesn't cover the picture. Only one shows at a time, in this order:

1. App-wide: agent not running (today's `connection.recovery` notice), agent setup problem, the permission notice, the login-item approval notice.
2. The open device's: a refused write (`pointer.problem`, `buttons.problem`, `camera.problem`, with Dismiss), then a sleeping mouse ("Asleep or out of range. Move the mouse to wake it.", moon symbol, no yellow).

The capsule holds a symbol (yellow triangle only for real problems), one short line, and at most one button. Today's notices carry longer explanations and sometimes more than one button: clicking the capsule opens a popover with the full message and all of its buttons (builder's call on exact form, so long as nothing today's notices say or offer is lost). When several apply, the popover or a count in the capsule must make the others reachable.

### Stage: a mouse

- The button map, centred in the stage, as large as fits (today's `ButtonMap` and callouts, unchanged in look). While `buttons.panel` loads, the existing progress or Try Again states sit in its place.
- No device header: the tab carries the name; the status item carries the rest.
- **Bottom bar: the apps capsule.** One glass capsule, centred at the bottom of the stage, showing the current profile ("All Apps", or the app's icon and name). Clicking it opens a menu: All Apps, a divider, every app with a profile (marked as today when it has scroll settings), a divider, Add App…, and Remove <App>'s … when an app is open (with today's confirmation). It never grows with the number of apps. The one-line legend shown while an app is open ("Dimmed buttons do what they do in All Apps…") moves to a quiet line directly above or below the capsule.
- A mouse that's unreachable or waiting: the button map area shows the device's render or symbol dimmed, the bottom bar is hidden, the panels are hidden or disabled, and the banner says what to do.
- Background: the plain window background. No light or gradient behind the mouse.

### Stage: the camera

- **The picture** keeps its stream's aspect ratio, scaled to fit the area between the toolbar (and banner) and the bottom bar, beside the settings panels. Continuous rounded corners. Never cropped. The framing gestures, grid, mirror, placeholder and "zoom in first" hint behave as today.
- **Glow.** Behind everything, the window is filled with a heavily blurred, dimmed copy of the picture, so the space the picture doesn't fill takes on its colours. Off under Reduce Transparency and whenever the picture isn't running (then the plain background and the still light, below). The user wants to judge this once built; it must be one switchable piece so it can be replaced by the still light without touching the rest. It must not open a second capture session or change the camera's format.
- **Bottom bar**, centred under the picture, two glass groups:
  - camera profiles as tabs ("Custom" as the selected, inert entry when none matches), with Save as New…, Rename… and Delete in a trailing menu; when the tabs don't fit the stage's width, the group collapses to one capsule with a menu, like the apps capsule;
  - Mirror, Grid and Pop Out (toggles as today, same symbols and help).
- **Without the camera**: a placeholder the picture's shape and place, with the camera symbol and today's "The camera isn't connected…" message; no bottom bar; only the Lighting panel. Everything returns in place when the camera does, and the Lighting panel keeps its state (selected point, open city search) across that, as today.

### Settings panels

- A column 360 pt wide at the trailing edge, inset from the window edge, scrolling vertically. It starts clear of the toolbar with visible space under the status and buttons, and panels scrolling up fade out before they reach the toolbar (the system scroll edge effect if it gives this, else a mask).
- Each group is its own glass panel (regular glass, continuous corners, concentric with the window where practical), with 10 pt between panels, all in one `GlassEffectContainer` whose spacing is smaller than the gap so panels never merge.
- Inside a panel: today's `SettingsCard` content. Headline title, hairline-split rows, optional note. Nothing inside a panel is glass or a material: the light curve's value tags and any other `.regularMaterial` used inside a panel become fills. Text on glass should be primary wherever legibility needs it; carry hierarchy with size and weight before reaching for secondary.
- **Mouse panels**, in order: the open app's scrolling panel (only while an app profile is open on the MX Master 4), Pointer, Scrolling, Wheel & Panel (or Wheel), Advanced. Advanced stays a disclosure, remembered.
- **Camera panels**, in order: Framing (field of view, zoom, and the resolution and frame rate pickers with their notes, moved here from under the preview), Lighting, Exposure, Colour, Focus. The Profile card is gone; its chips and buttons are the bottom bar, and its note becomes help text there.
- **A still light** sits behind the column on a mouse's stage (and on the camera's when there's no glow): a soft, neutral grey radial light, fixed, so the glass has something to pick up. Grey only. It fades with the panels when they're hidden.
- **Hiding.** The toolbar toggle slides the column out and the stage takes the full width; the bottom bar and banner re-centre. Animated, instant under Reduce Motion. Remembered across launches, one setting for the whole window.
- **Narrow windows.** When the window is too narrow for a usable stage beside the column (about 860 pt; builder to tune), the stage takes the full width and the column, when shown, floats over it. This is the one case where the picture may be partly covered.
- Give the window a minimum size at which the toolbar's items and the bottom bar don't collide.

### What's removed

- `HomeView`, `HomeHeader`, `DeviceCard`, the navigation stack and its back button.
- The large page header (`DeviceHeader`/`PageTitle`/`MouseHeader`) from the window. The Brio's render no longer appears in the window; a mouse's render is its button map. Shared pieces still used elsewhere stay.
- `NoticeCard`/`ProblemBanner` placements in the window, replaced by the banner. The camera-away placeholder replaces its notice card.
- Code left unused by this is deleted, not kept.

### Docs

- `DESIGN.md` is rewritten where it describes the window: Overview, Layout (main window, device page, camera page), Elevation & Depth (the No-Lift rule now applies to content inside panels; panels are glass), Navigation, Device Header, Cards, and the Do's and Don'ts that say cards are quaternary fills with no glass. Sections on the menu bar panel, floating preview, key light and menu bar icon stay.
- `CLAUDE.md`: the deployment target line.
- `PLAN.md`: Phase 10 entry and decisions log.
- The agreed implementation plan is saved to `docs/plans/phase-10.md` before code, per the project workflow.

## Order of work

1. Raise the target to macOS 27 and restyle the settings cards as glass panels on today's camera and mouse pages, as its own commit. This is a **blocking checkpoint the user runs**. The builder may open the app's window to look at its own work (visibly, never a hidden window), but the user installs the build and judges, by eye, text legibility (including at the "ultra clear" end of the system's Liquid Glass setting and in light appearance) and smooth scrolling beside the live picture. The builder supports it with SwiftUI previews and the contrast specialist's measurements, but the user's eye decides. **If it fails**, the agreed fallback is one glass panel with today's filled cards inside it. Steps 2 and 3 may be planned before the verdict but not built. (Author's call, not discussed with the user in this detail.)
2. The window shell: toolbar tabs, status, banner, panel toggle, shortcuts, the opening device.
3. The camera stage, then the mouse stage with the apps capsule.
4. Docs, removal of dead code, code-simplifier, the accessibility specialists, and the phase's review checkpoint.

One conventional commit per step, no AI attribution, as `CLAUDE.md` requires.

## Left to the builder

- Exact metrics, radii, animation timings and the narrow-window threshold, within `DESIGN.md`'s existing scale.
- How the device tabs carry their status dot within system controls.
- The banner popover's form.
- How the glow is produced.
- Whether panels reuse `SettingsCard` with a new background or a new container; how the stage/panels split is shared between the two pages.
- Light appearance values for the still light.

## Reference

Interactive HTML sketches of the agreed look are in `.tmp/mockups/` (untracked; `round-5.html` is the latest, `round-2.html` shows the picture-fitting behaviour). They're layout sketches with glass faked in CSS and three device tabs; where they differ from this document, this document wins. They're deleted when the phase is done.
