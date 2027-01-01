---
name: MXBar
description: A native macOS menu bar app and window for an MX Master 4, an MX Anywhere 3S and an MX Brio, with the key light that lights the Brio's picture.
colors:
  accent: "#0A84FF"
  state-good: "#30D158"
  state-low: "#FF9F0A"
  state-critical: "#FF453A"
  state-problem: "#FFD60A"
  card-fill: "rgba(255, 255, 255, 0.05)"
  quiet-fill: "rgba(255, 255, 255, 0.08)"
  label: "rgba(255, 255, 255, 0.85)"
  label-secondary: "rgba(255, 255, 255, 0.55)"
typography:
  card-title:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "13px"
    fontWeight: 600
  body:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "13px"
    fontWeight: 400
  note:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "12px"
    fontWeight: 400
  caption:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "10px"
    fontWeight: 400
rounded:
  row: "8px"
  preview: "16px"
  point-editor: "10px"
  panel: "16px"
  floating-preview: "16px"
  card: "12px"
  capsule: "999px"
spacing:
  hairline-row: "6px"
  panel: "10px"
  card: "12px"
  panel-padding: "14px"
  stage: "24px"
components:
  card:
    backgroundColor: "{colors.card-fill}"
    rounded: "{rounded.card}"
    padding: "12px"
  settings-panel:
    textColor: "{colors.label}"
    rounded: "{rounded.panel}"
    padding: "14px"
  chip:
    backgroundColor: "{colors.quiet-fill}"
    textColor: "{colors.label}"
    rounded: "{rounded.capsule}"
    padding: "4px 10px"
  chip-selected:
    backgroundColor: "{colors.accent}"
    textColor: "#000000"
    rounded: "{rounded.capsule}"
    padding: "4px 10px"
  capsule-slider:
    backgroundColor: "rgba(255, 255, 255, 0.95)"
    rounded: "{rounded.capsule}"
    height: "26px"
---

# Design System: MXBar

## Overview

**Creative North Star: "The Device's Own Page"**

MXBar looks like an app Apple might have shipped for these three MX devices. The key light isn't a fourth: it's how the Brio's picture is lit, so it has no page or tab. Its everyday controls are in the menu bar panel's Key Light card, its curve through the day is in the Light section of the camera's inspector, beside its picture, and its city and channel, set once, are a Key light section in Settings. Everything is system material, SF Pro and native controls (switches, sliders, segmented pickers, pop-up menus), with one stated exception, the light's thick sliders and its chart; the identity comes from structure, not from ornament. The window is the open device's stage: the device fills it (a mouse's button map, or the camera's live picture), its name is a tab in the toolbar, and its connection and charge sit at the toolbar's trailing end. The menu bar panel leads with the camera's picture, because it answers one question: how do I look? Settings are in glass panels sized to their content, never the stock full-width grouped Form.

Density is calm and Mac-sized: 13 pt body, 18 pt between groups of settings, 24 pt around the stage. The menu bar panel is a fixed 360 pt column: the live picture, the key light's controls, and the connected mice's batteries. Colour is withheld almost everywhere, so when it appears (a green battery, an amber one, a yellow warning) it means something.

The rendered values below are the dark appearance. Light appearance and the user's chosen accent come for free from the semantic SwiftUI styles; the semantic style is normative, the hex is its dark rendering.

**Key Characteristics:**
- System materials, SF Pro and native controls, apart from the light's own sliders and chart.
- In the window the device is the one image: a mouse's render with its button callouts, or the live picture. In the menu bar panel the one image is the live picture.
- Settings float beside the device in content-sized glass panels. MXBar draws no borders or shadows on them.
- Colour carries state; the system accent carries controls and selection. The light's temperature is the one colour that is information.
- Numerals are monospaced so changing values don't shift.

## Colors

A neutral system palette with one user-chosen accent and a small set of state colours.

### Primary
- **System Accent** (`Color.accentColor`, dark default #0A84FF): selected chips, the selected segment, switches and slider fill, the line, dot and border of the button callout under the pointer, the keyboard or an open editor, and the "<App> only" mark on a button an app changes. Follows the user's macOS accent setting.

### Secondary (state only)
- **Charged Green** (`.green`): battery 30% and over.
- **Running-Low Amber** (`.orange`): battery under 30%.
- **Nearly-Empty Red** (`.red`): battery under 15%, and a 22% red capsule behind a mouse that low in the menu bar panel; also the live dot while the Brio is streaming (to MXBar or another app), beside the camera's status in the toolbar, and in the menu bar icon, its centre while the camera is live and the sliver left in a low mouse.
- **Warning Yellow** (`.yellow`): the triangle on problems (agent not running, a failed write, the panel's warning line).

### Neutral
- **Card Fill** (`.fill.quaternary`): the menu bar panel's Key Light card and warning line (which lightens to the quiet fill on hover), the light point's editor, and the button map's fallback grid.
- **Quiet Fill** (`.fill.tertiary`): unselected chips, the battery track.
- **Label** (`.primary`) and **Secondary Label** (`.secondary`): names and values; status lines, captions, percentages. In the glass inspector all text is primary.

### Light (information only)
- **Temperature Gradient** (`LightTint`): the colour of the light at each temperature, from a deep amber at 2900 K through near-white at 5600 K to pale blue at 7000 K. It's the track of the temperature slider, and the fill, line and points of the light curve.
- **Brightness White** (white 95%): the brightness slider's fill, with a hairline edge in light appearance.

### Named Rules
**The State-Only Rule.** Colour other than the accent appears only to report state: battery level, live, problem. Nothing is coloured to decorate. The exception is the temperature gradient, which shows the very thing being set: what colour the light is. It's used nowhere else.

**The Accent-for-Choice Rule.** The accent marks what is selected or adjustable (chip, segment, switch, slider, the chart's selected point, a floating preview button that's on). It never marks a status.

## Typography

**Font:** SF Pro, through SwiftUI text styles only (no fixed point sizes for text, so Dynamic Type and the system scale hold).

**Character:** One family, weight and size do the work; monospaced digits wherever a number can change.

### Hierarchy
- **Card title** (`.headline`, 13 pt semibold): settings group titles, notice titles, "Key Light" in the menu bar panel.
- **Body** (`.body`, 13 pt): row names, values (monospaced digits), the panel's warning line.
- **Away line** (`.title3`): under the render of a mouse MXBar can't find, what to do about it.
- **Note** (`.callout`, 12 pt): panel notes, the resolution note in Framing, the wheel mode's description, the chart's value tags, the line under the button map, "Editing" beside its menu; in the menu bar panel, the capsules over the picture, the battery line, the Keep line and the light's problem line.
- **Caption** (`.caption`, 10 pt): a callout's control name, the chart's axes.

The toolbar's tabs and status use the system's own text sizes.

### Named Rules
**The Steady Numbers Rule.** Every live number (battery, DPI, slider values, zoom, times of day) uses `.monospacedDigit()`.

## Layout

- **Menu bar panel:** fixed 360 pt wide, 10 pt padding, 10 pt between blocks, as tall as its content. Order: the live picture (16:9, the panel's full width) with its status row under it, the Key Light card, a warning line (only when there's a problem), then the battery line (only when a connected mouse reports one) with the More button at its trailing end. The More button is always there, on its own when no mouse shows. No footer. Everything outside a card is inset 12 pt, so its text lines up with the cards'. The picture starts when the panel opens and stops when it closes. No camera controls and no mouse settings: those are in the window.
- **Main window:** opens where and at the size it was last left (1500 by 895 pt the first time) and goes no smaller than 720 by 540. The top row is the system's toolbar, its title removed and its background hidden so the window reads as one surface: the device tabs after the window controls, flexible space, then the status, Settings and the panel toggle. Below it is the open device's stage, with 24 pt around it (12 pt above): the banner when there is one, the device, then the bottom bar.
- **Settings:** one inspector 360 pt wide, 16 pt in from the trailing edge, the column's full height (see Inspector under Components), on every page. The stage, banner and bar take the space it leaves. A page is narrow below a width of its own: the camera's below 920 pt, a mouse's below 1060 pt, the least that leaves the mouse its full size beside the inspector (at 920 pt it had 124 pt and was smaller than its own labels). On a narrow page the stage takes the full width. There the camera's inspector floats over the picture, and the part of the picture under it is dimmed as the glow is, so its text stays readable; the banner and bar stay centred in the space it leaves. A mouse's inspector starts tucked away instead, because the button map's labels stand either side of the mouse and need the whole stage: the toolbar's toggle, ⌃⌘I and the View menu open it over the map for the moment, which leaves the saved choice for wide windows as it was, and it's put away again when the window's width crosses 1060 pt, another device's tab is chosen, the mouse goes or comes back, or the window closes. A label under it can't be reached until it's closed, and nor can that label's dot, since the editor opens from the label; an editor already open closes as the inspector comes over the map.
- **Hiding the settings:** the toolbar's Show/Hide Settings Panels button (⌃⌘I, also in the View menu) slides the inspector out and the stage takes the full width. One choice for the whole window, remembered across launches; on a mouse's page in a narrow window it opens them for the moment instead (see Settings above). The slide is 0.25 s ease-out, instant under Reduce Motion. The stage is the same view in every arrangement, so a live picture keeps running through a resize or a toggle.
- **Mouse page:** on the stage, a row with the "Buttons" heading (`.title3` semibold) at the leading side and, at the trailing side, "Editing" in callout beside the Editing menu; under it the button map, as large as fits; under that one line in callout, at full strength (secondary is too faint over the stage in the light appearance), saying how to change a button, or which ones the open app changes. Where the row is too narrow for all of it (an app with a long name, with the inspector over a narrow stage) the word "Editing" goes first, then the heading; the menu stays whole. No bottom bar. While the buttons are being read there's a spinner in the map's place, or a Try Again button, and the Editing menu stays in reach. Buttons only show under the app the menu names: choosing another app closes any open editor and shows the spinner until that app's buttons arrive. The inspector holds the open app's scrolling first (only while an app is open on the MX Master 4), then All Apps (see Mouse Settings). A mouse MXBar can't find keeps its tab and page: its render (or symbol) at 40% with a line saying what to do, no heading, no menu and no inspector, and the toggle disabled.
- **Camera page:** the picture on the stage, whole, in the stream's shape (16:9 until it's known), with 16 pt corners; the bottom bar under it. Its settings are one inspector with three sections: Frame (Framing: field of view, zoom, pan, tilt and Reset Framing; Format: resolution and frame rate, which don't wait for the camera to be read), Light (the Light section below, which doesn't wait for the camera at all) and Image (Exposure, Colour, Focus). Frame shows on the first visit, and the section chosen is kept as long as the window is open, never saved. Without the camera a placeholder takes the picture's shape and says "The camera isn't connected", the bottom bar goes and the inspector shows Light, its picker dimmed and out of use but in place, so nothing jumps as the KVM switches; the earlier section returns with the camera, unless the light was changed or a point picked while it was away, and then Light stays; a message on the stage is centred in what the panels leave uncovered; everything comes back in place when the camera does. Once visited the page stays in the window, out of sight and with the camera let go while another tab is shown.
- **While the camera starts:** every live picture (the stage, the menu bar panel, the floating preview) shows the loading picture until the first live frame covers it: one frame the owner takes from Settings › Camera (Take Picture, Retake, Remove, with a small thumbnail), blurred heavily (640 px wide, 14 px Gaussian) before it's saved so it's only the shape of someone at their desk. It's kept in MXBar's folder in Application Support, so it's there from the first open after launch. The camera's frames are only read for the moment one is being taken. With none taken, the grey placeholder and its camera symbol show.
- **Inside panels:** 4 pt stack, each row padded 6 pt vertically with a hairline divider between rows; rows put the name leading and the control trailing (12 pt minimum gap, 22 pt minimum height). Slider rows put name and value above the track.
- **Choices** (chips) sit in a row. DPI presets go under their name when they don't fit beside it; camera profiles collapse into one menu when they don't fit the bottom bar.

### Named Rules
**The Getting-Ready Rule.** The menu bar panel holds only what helps before or during a call: the picture, the light on it, and a battery about to matter. A missing camera or dongle keeps its place as one quiet line, because its absence answers the question; a missing or sleeping mouse is left out. Problems are one line that opens the window, where the whole story and the buttons are.

**The Pinned Preview Rule.** On the camera page the picture never scrolls away and is never cropped; its settings scroll beside it so every change is seen as it's made. Only in a window too narrow for both do they cover part of it.

## Elevation & Depth

The device and its settings are two layers. The stage is flat on the window; the inspector, the bottom bar and the banner are regular glass floating over it, and the toolbar's items are the system's glass. Each group of glass shapes shares one `GlassEffectContainer` whose spacing is smaller than the gaps, so they never merge. Nothing inside the inspector is glass or a material: it's content, on fills, with primary text.

Behind the glass, so it has something to pick up:
- **Still light:** a soft, neutral grey elliptical light behind the inspector (white 62% at 22.5% opacity in dark appearance, white 45% at 17.5% in light), spilling 90 pt past it. It doesn't move, and it fades as the inspector is hidden. Off under Reduce Transparency.
- **Picture glow** (camera page): the picture again, blurred 80 pt and heavily dimmed (black 72% in dark appearance, white 70% in light), filling the window while the preview runs. It's a second layer on the same running session, so it never opens the camera again or changes its format. It covers the still light. Off under Reduce Transparency.

A mouse's stage has no light or colour of its own behind the mouse.

The menu bar panel is regular glass with 16 pt corners, as the system's own are. The other floating layers are the `.regularMaterial` capsule of the "zoom in first" hint over the camera's picture, and the floating preview's round glass buttons. The light curve's value tags are opaque grey capsules, since they can cover the curve. The menu bar panel and the floating preview are windows, so macOS gives them its window shadow. MXBar draws two shadows of its own, for legibility: 1 pt under the charging bolt inside the battery bar, and 1.5 pt under the temperature slider's thumb, which sits on a pale gradient.

### Named Rules
**The No-Lift Rule.** Panels, cards and their rows cast no shadow and carry no border; depth comes from the glass under the content, and from materials on transient overlays.

## Shapes

Continuous (squircle) corners throughout. The inspector, the camera's picture on the stage, the menu bar panel and the floating preview 16 pt; cards, and the picture and warning line in the menu bar panel, 12 pt; the light point's editor inside the Light section 10 pt. Chips, the banner, the bottom bar's groups, the battery bar, the light's sliders and material overlays are capsules; the floating preview's buttons are circles.

## Components

### Device Render
Logitech's render of the device, fetched at runtime into MXBar's cache: the top-down view for a mouse, in the colour the mouse reports (graphite until it reports one). The window shows it on the stage of a mouse MXBar can't find, up to 360 pt tall at 40% opacity, with the device's SF Symbol standing in until it's fetched. Scaled to fit, never cropped. Hidden from accessibility (the line under it speaks). The camera's page shows the live picture, not a render.

### Button Map
A mouse's side render, centred on the stage and as large as fits, with a callout per button in a column either side at the button's height, pushed apart so none overlap. Each callout is a plain button drawn as a black tag, as Options+ labels its buttons: black fill, 6 pt corners, a 1 pt white 14% border, 10 by 7 pt padding, and dark-mode text in light and dark mode alike, so it reads the same over pale and graphite renders. Inside: caption control name, then the action in body text (two lines; four for a gesture button, whose directions are listed with SF Symbol arrows). Leader lines run from callout to button: a 1 pt white line over a 3 pt dark halo, ending in an 8 pt white dot with a dark ring, so they read on pale and graphite renders. Left and right click aren't shown: they always click, so MXBar doesn't offer to change them.

A button's editor opens from its callout or from its dot on the mouse. The dot's target is a circle as large as fits without reaching its neighbour's (a 6 to 18 pt radius), for the pointer only: the callout is the one button per control for the keyboard and VoiceOver, so neither meets a control twice. The pointer over the callout or the dot, keyboard focus on the callout, or an open editor lights all three together: accent line and dot, and a 1.5 pt accent border on the tag; the cursor is a pointing hand. The lines themselves do nothing. When an editor opened from the keyboard closes, focus goes back to its callout; one opened with the pointer leaves focus where the closing click put it. The keyboard and VoiceOver go down the leading column of callouts, then the trailing one. A callout's help is its whole text, for an action too long for its tag.

In an app's profile every action is in full-strength text, whoever set it. A button the app changes carries "<App> only" under its action in caption and the accent colour; the rest show what All Apps does. Nothing is dimmed. The line under the map says "Buttons marked “Safari only” have their own setting in Safari.", or, for an app that changes none, that every button does what it does in All Apps and a click changes it for that app. It says whose the setting is, not that it differs: an app can be given the very action All Apps has. Labels never overlap. When a column of them comes out taller than the map, by adding up its labels' heights, that column's gesture labels shorten. It takes a short window and a full column: three gesture buttons down one side, or two with two tall ordinary labels beside them (an action of two lines and an "only" line). A shortened label shows the press and, under it in caption, "and 4 swipes"; all of it stays in the label's help, for VoiceOver and in the editor. When no render is cached the callouts are a grid of cards, which keeps clear of an inspector floating over the stage and scrolls when the window is too short for them all.

### Action Inspector
A 340 pt popover from the callout: a headline title, the control's name in All Apps and "Back · Safari" in an app's profile, so it's never in doubt whose button is being changed. Then one row per slot (Press, Hold, a row per gesture direction, Turn up and Turn down for the thumb wheel) with a pop-up menu of actions on the trailing side, a switch for gestures where the button supports them, a Reverse direction switch for the thumb wheel (it swaps the Turn up and Turn down actions; disabled unless they're Scroll Left and Scroll Right), and Reset to Default. Switches sit at the trailing edge, under the menus. In an app's profile the rows are the ones an app can set (the press, or the thumb wheel's two turns); under them "As in All Apps" lists, in callout, what the button still does as in All Apps: everything, until the app has a press of its own, then nothing. An app's own press replaces the whole button in that app (the agent's rule), so on a button with a hold, swipes or hold-to-scroll one more line says what a press chosen here costs, or has cost: "A press chosen here replaces the whole button in Safari: its hold won't work there." An app's thumb wheel is saved as a pair (the bridge's rule): both turns follow All Apps until the app chooses one, then neither does, the other being fixed at what All Apps had. One line says so, before ("A turn chosen here gives Safari its own wheel: both turns are saved for it.") and after ("Safari has its own wheel. Its turns no longer follow All Apps."). The button is Same as All Apps, which removes the app's own action and brings the rest back. Removing an app's profile is in the Editing menu. The action menu leads with Do Nothing, then a submenu per category, then Custom Shortcut…, which records a key combination and shows it as ⌃⌥⇧⌘ glyphs while held; a key MXBar can't send keeps the recorder open with the reason.

### Transport Badge
How a connected mouse reaches the Mac, after its battery: the Logi Bolt mark (traced from upstream's `bolt.svg`, drawn as a SwiftUI shape in the text's colour, 13 pt in the toolbar's status, labelled "Logi Bolt" for VoiceOver and on hover), or the Bluetooth mark, drawn the same way as a 2.2-unit stroke on a 24-unit grid (SF Symbols has no Bluetooth glyph for apps) and labelled "Bluetooth".

### Battery Meter
Percentage (monospaced; secondary in the menu panel, primary in the toolbar) then a capsule bar: track in quiet fill, fill in green, amber or red by level, minimum 4 pt so empty still shows. Bar 26 pt long in the menu panel, 34 pt in the toolbar, height 38% of its length. A white bolt overlays it while charging. Reads as one accessibility element.

### Panels and Cards
- **Inspector:** one regular-glass surface, 16 pt corners, the column's full height, from 12 pt under the toolbar to 24 pt above the window's edge, so it's the same size whatever it shows. What's inside scrolls within the glass: settings groups 18 pt apart, 14 pt in. All text in it is primary, borderless text buttons (Reset, Add) included: secondary is too faint on glass, so size and weight carry the hierarchy. No page has separate glass panels.
- **Section picker** (camera page): at the inspector's top, 14 pt in, the system's segmented picker (Frame, Light, Image), which never scrolls. The chosen section scrolls under it. A hairline appears under the picker once rows have scrolled past it, and they stop there. Changing section starts the new one from its top, and changes nothing on the stage. A mouse's inspector has one section and nothing above its groups.
- **Settings Group:** a headline title with no symbol (the device is the only image), hairline-split rows, an optional callout note. No glass of its own: it's content in the inspector.
- **Disclosure:** a row in a settings group that opens from its title, for what's set once if ever. A chevron leads the title (medium weight) and turns a quarter as the rows fade in over 0.2 s (at once under Reduce Motion), indented 20 pt under the title. Closed, the row says at its trailing side what's inside in a word or a figure, when there's something true to say. Closed until it's opened, then remembered. The mouse's Scrolling, Wheel & Panel and Advanced are disclosures.
- **Card:** content-sized, card fill, 12 pt corners, 12 pt padding. In the menu bar panel, and the button map's fallback grid when there's no render (4 pt padding).

### Chips
Capsule buttons for camera profiles and DPI presets: 10 by 4 pt padding, quiet fill and primary text at rest; accent fill when selected, with the selected trait for accessibility. The text on it is white where white has 4.5:1 on the user's accent colour, else black, as on the default blue. Unselected chips darken to `.fill.secondary` on hover; selection changes ease over 0.15 s. "Custom" shows as a selected, inert chip when no profile matches. Camera profile chips are in the bottom bar, DPI presets in the Pointer panel.

### Inputs / Fields
Native controls, small control size for switches and buttons inside panels: `.switch` toggles, sliders without tick marks (values snap in code), segmented pickers for the field of view and the scroll wheel, pop-up menus for resolution and frame rate (in Framing, with a note on who else the choice affects, or, when Emmex couldn't tell whether another app has the camera, that the preview kept the camera's resolution); a preview that couldn't start says why where the picture would be, with a Try Again button, and under Format the resolutions stay on offer, the frame rate is off until something is streaming, and the note says the preview isn't running and what picking a resolution would do, report rate, anti-flicker and the light's channel, button-style "Auto" toggles beside the camera's sliders. While Auto is on its slider is disabled but keeps its value and position, showing what the camera had chosen at the last read (not polled, since every read seizes the camera); a slider another Auto sets, such as Gain under auto exposure, shows an "Auto" label instead of a toggle. The camera's sliders write to the device while dragging and save on release; a turn of the wheel over the picture saves once the wheel has rested, unless a reset, a profile, a pinch or the slider has set the zoom since, which then stands; a mouse's write on release.

A control shows a mini spinner beside it only when its own write takes longer than 0.3 s. Most finish sooner, and a spinner for those is only a flicker.

### Capsule Slider
The one control MXBar draws itself, for the key light only: in the panel's Key Light card and the Light section's levels and point editor. A 26 pt capsule, thick enough to read as the light rather than as a setting, under its name and value (`SliderValue`: figures in monospaced digits, primary).
- **Brightness** (1 to 100%): a white fill growing from the leading end, with a dark `sun.max.fill` at its start, over a secondary fill.
- **Temperature** (2900 to 7000 K in steps of 100): the temperature gradient end to end, with a round white thumb holding a `thermometer.medium`.

It behaves as the system's slider does. It can be dragged from anywhere on it: the thumb stays under the pointer when picked up by it, and comes to the pointer otherwise. A click that changes nothing doesn't take over from Auto. Tab reaches it with keyboard navigation on, with the system's focus ring; the arrow keys move it a step and VoiceOver about a twentieth of its range. A drag sends as it moves and saves on release; each step from the keyboard or VoiceOver is sent and saved. While the light is off the white goes grey, the gradient fades, and it stays usable.

### Typed Value
A value that can be clicked and typed over, used for the tracking speed. At rest it's an ordinary value in primary text; on hover it gains a quiet fill with 5 pt corners. Clicked, it becomes an 84 pt rounded text field holding the value, unit and all. Return sets it, moved to the nearest value the mouse has; anything that isn't a whole number beeps and stays open. Escape or going anywhere else leaves the value as it was.

### Navigation
The window always shows one device. There's no home page and nothing to go back to. A fresh launch opens on the first device shown, the MX Master 4, so opening the window at launch never starts the camera, or the key light with it. While MXBar keeps running, reopening the window returns to the device it was left on; the choice isn't remembered across launches. ⌘1 and ⌘2 choose a device (⌘3 when the MX Anywhere 3S is shown again).

A click on the menu bar icon opens the panel; a right click or Control-click opens a menu with Open MXBar, Settings… (⌘,) and, below a separator, Quit MXBar. The panel's More button opens the same menu. Open MXBar and the panel's warning line show the window on whichever device it was left on.

### Device Tabs
A system tab picker at the leading end of the toolbar, one tab per device shown: a mark and the name. A system tab draws text in one colour, so the mark's shape carries the state: ● connected, ◉ the camera live, ○ away (asleep or not found). VoiceOver reads the name and the state ("MX Brio, live"). A device that's away keeps its tab and can be chosen. Nothing else in the toolbar moves the tabs.

### Toolbar Status
How the open device is doing, at the trailing end, so a change in width grows into the empty space. A connected mouse shows its battery meter and transport badge; otherwise the words for its state ("Asleep", "Not found. Check the Bolt receiver.", "Waiting for Input Monitoring"). The camera shows a red dot while it's streaming, then "Live", "In use by another app", "Connected over USB", "Not connected" or "Checking…", with the resolution and frame rate ("1080p · 30") while the preview runs. It has no glass behind it, since it's read and not pressed, and it's one accessibility element. Settings (a gear) and the panel toggle (`sidebar.trailing`) follow it.

### Banner
One glass capsule, centred under the toolbar over the stage, which moves down to make room. It shows the first notice: a yellow triangle (a moon for a mouse that's only asleep), one line, a count when there are more, and the first button that helps. Clicking it opens a popover with every notice in full and all their buttons. Order: agent not running, agent setup, permission, Login Items approval, a refused change (with Dismiss), then a sleeping mouse. It's gone when there's nothing to say.

### Bottom Bar
Glass capsules centred under the camera's picture. A mouse's page has none: the app being edited is named in the Editing menu above the map.
- **Editing menu** (mouse, above the map, not in a bar): the profile shown, "All Apps" or the app's icon and name, cut to 28 characters with the whole name in its help and for VoiceOver ("Editing, Safari"). A regular-size glass menu button in a capsule, as wide as its title: All Apps, then every app with buttons or scrolling of its own (marked "(scrolling)" in the list if it has scroll settings), then Add App… and, with an app open, Remove its settings (after a confirmation). Choosing an app to edit applies nothing to the mouse.
- **Camera profiles:** chips in one 36 pt capsule with an ellipsis menu (Save as New…, and Rename… and Delete for a saved profile of your own), or one menu when they don't fit. They appear once the camera's settings are read.
- **Picture controls:** Mirror, Grid and Pop Out as icon toggles in a second capsule, shown whenever the camera is connected, disabled until the preview has its modes.
- **Save line** (camera): 4 pt under the capsules, one callout line, "Camera changes save to Desk", while a profile the owner saved is selected; it truncates in the middle, with the whole name in its help. Nothing for a built-in profile or Custom, which take no changes, and it names only the camera: the light and Mirror, Grid and Pop Out belong to no profile. Its room is kept whenever there's a saved profile to choose, and while the camera's settings are read again after a reconnect, so neither choosing one nor a KVM switch resizes the picture twice. Its help adds that resolution and frame rate are kept for the camera, not in a profile.

### Panel Picture
The live preview at 16:9 with 12 pt corners, and nothing drawn over it. Under it, one row 36 pt tall in `.callout`. At the leading side, 12 pt in so it lines up with the cards' text, what the camera is doing: "Starting camera…" until the preview runs, then a red dot with "Live" or "In use by another app". The dot goes only with a stream, never with the loading picture. If the preview runs a moment before the camera counts as streaming, the place is kept and left empty, so the row never changes height. At the trailing side, 8 pt in, Pop Out: a capsule on a tertiary fill (9 by 4 pt padding) with `pip.enter`, its name and the shortcut in secondary; Put Back and `pip.exit` while the floating preview is up. Where there's no room it drops the shortcut, then its name; the status is never the one to give way. When there's a reason for no picture, such as no Camera access, the preview explains it with its own button, and there's no row. With no Brio, a card with the `web.camera` symbol and one or two short lines takes the picture's place, and the light stays usable.

### Preview Placeholder
What stands where the picture will be, in every live preview: a vertical grey gradient (white 27% down to 17%), the same in light and dark appearance, with a light-weight `web.camera` at 25% white while the camera starts. No spinner. The picture fades in over it in 0.3 s (at once under Reduce Motion). Messages, such as no Camera access, sit on the same grey without the symbol.

### Key Light Card
The only adjustable thing in the panel, 12 pt between rows: "Key Light" in headline with a switch, then the Brightness and Temperature capsule sliders. Above each track, its name at the leading side and, at the trailing side, two columns that never move: how the level is set, then the value in figures ("42%", "4300 K"; monospaced digits, primary, in the room the widest value needs). In Auto both follow the curve through the day and the first column is the word "Auto" in secondary. Moving a slider takes over until the light next goes dark, and a small Use Auto button takes the word's place, as tall and wide as the row already allowed, and hands back only its own level. Help on a value says it's what Emmex sends, since the light doesn't report its levels. While the light is off both sliders stay usable, grey and faded; moving the brightness switches it on. Without the dongle the card is one line, "Key Light" and "Dongle not plugged in". Turning on with the camera isn't here: it's set once, in the camera's Light section.

**The line under the sliders** says how long the levels last, in callout and secondary, below the sliders so nothing being dragged moves: "Levels for next time" while the light is off, "Manual until the light turns off" while either level is set by hand, and nothing in Auto. The Keep line takes its place when there is one, and is exactly as tall. A change the dongle refused is a line of its own above it, a yellow triangle and a secondary note, and is never replaced by it.

**The Keep line.** Once a value set by hand has stayed put for 10 seconds and is well off the curve (5 points of brightness or 200 K), the line under the sliders becomes an offer: `clock.arrow.circlepath`, "Brighter than usual for 2 pm" and a small Keep button. When both values are off it reads "Brighter and cooler than usual", with no room for the time. Keep changes the curve, returns the sliders to Auto and turns the line into a check mark, "Your 2 pm is now 90%" and Undo, until the panel closes. After dark, when the night is one level, Keep moves the whole night to the new one and the line reads "Your night is now 15%"; a night shaped by hand gets a point like any other time. Undo puts the curve back and leaves the light as it was set by hand. Callout, secondary; it never asks twice about a value taken back.

### Light Section
The inspector's section for how the picture is lit. It's all saved settings, so it works without the camera, and without the dongle. Two groups. **Key light** leads with the panel's Brightness and Temperature sliders and the line under them, where someone coming from the menu bar panel looks for them, and so a level set by hand here can become a point on the curve; without the dongle a line says it isn't plugged in and changes are kept. Under them, a "Turn on with the camera" switch (on by default). On glass the levels' quiet text ("Auto", the line, a refused change) is primary. **Through the day**, a headline with the Undo and + buttons at its trailing end, is the curve. The city and the channel are in Settings.

- **The chart** is 150 pt tall. The curve's height is brightness and its fill is the temperature gradient's colour at each time of day, so one shape shows both; there's no key. A smooth curve that never overshoots its points, with percentages at the trailing side, dashed lines at sunrise and sunset with their times on the axis, and a line for now under a tag with its values. There are no temperature labels on the fill: a tag follows the pointer along the curve with the time, brightness and temperature there. The light follows exactly what's drawn.
- **Points**, 2 to 12, each keep their distance from sunrise or sunset, so the curve moves with the seasons. They're 6 pt dots in the light's colour with a dark ring; the selected one grows to 9 pt with an accent ring. Drag one to move it, in 5-minute steps up and down the day, or use the arrow keys (left and right for time, up and down for brightness) and Delete; VoiceOver adjusts brightness and has actions to move and delete. The + button adds one at the current time, or in the widest gap if there's one there already.
- **Selecting:** none is selected when the page opens. A selected point stays selected through a change of section and while the panels are hidden. Clicking or dragging a point selects it, as does Tab or the + button; clicking an empty part of the chart, or Escape, deselects it. A drag that starts on an empty part does nothing.
- **Undo:** every change to the curve can be undone with ⌘Z and redone with ⇧⌘Z while the window is open, or undone with the small `arrow.uturn.backward` button beside the +, dimmed when there's nothing to undo. A drag is one step, from picking the point up to letting it go, whatever is pressed meanwhile (Escape closes the point's sliders and the drag goes on), and so is a run of the same key or stepper clicks less than a second apart. The Edit menu names each one, as in "Undo Move Point". A Keep from the panel counts too, once the camera's page has been opened in that window, and undo works whichever section is showing. The light follows each undo.
- **Reset Curve…**, a borderless callout button at the trailing end under the chart, asks first, then goes back to the starting curve. It's dimmed when the curve is already that one, can be undone, and leaves the location, channel and camera switch alone.
- **The selected point's values** sit in a tag beside it: on the outside of the day's curve, else inside, above or below, wherever it stays in the plot and off every other point, and off the line if it can.
- **The point editor**, under the chart, is a quaternary fill with 10 pt corners: "Light at 10:00 am" in medium weight, so its sliders aren't taken for the levels now, over where the point is ("3 h after sunrise"), a stepper for the time, a trash button, and the two capsule sliders. With no point selected it's gone, and one line says "Click a point to change it, or drag it."
- **Location**, in Settings' Key light section above the channel, is a city and today's sunrise and sunset, with a Change… button that opens a search in place: up to five cities, picked by click or with the arrow keys and Return, under a line saying what's typed goes to Apple Maps. While the text changes the last results keep their place at half strength, and nothing can be picked until the new ones are in. "Use Fixed Times Instead" goes back to 7:00 and 19:00, which also stand in where the sun doesn't rise or set that day. Coordinates typed into an older version show as "Custom location".

### Menu Bar Icon
The app icon turned inside out, drawn in code at 18 pt on a 36-unit grid: a solid rounded square, 30 units with 7.5-unit corners, with the mouse cut out of it (12 by 20 units, so the menu bar shows through) and the wheel left as a dot 2.8 units in radius. The image is that size in every state, so the icons beside it never move.
- **Camera live** (to any app): the dot is red. Colour alone, by the owner's choice (23 Dec 2026).
- **Light on:** the dot grows to 3.8 units in radius. Only while the dongle is plugged in.
- **A mouse low** (under 15% and not charging): a red sliver across the bottom of the cut-out mouse.

With no red it's a template image, coloured by macOS as every plain icon is. With red it's drawn for the menu bar's own appearance, which follows the wallpaper. VoiceOver reads "Emmex, camera live, key light on, mouse battery low", naming only what applies.

### Panel Motion
The panel fades in and out over 0.15 s ease-out, growing from 96% and shrinking back to it about the icon's middle on its top edge, so it comes out of the icon. The camera is let go of as the fade starts, not when it ends. There's no motion under Reduce Motion, and it closes at once for the right-click menu, a choice from a menu, sleep, and a change of Space or display.

### Warning Line
The panel's one mention of a problem: yellow triangle, a few words on one line, a trailing chevron, on the card fill with 12 by 9 pt padding. Only the first problem shows, causes before effects. The whole line is a button that opens the window.

### Mouse Settings
Plain names for what the mouse does, with the technical value where the user knows it.
- **All Apps** is the group's title, and the pointer's rows lead it with no title of their own: "Tracking speed" in DPI, with a typed value and preset chips. "Pointer speed" shows only for a mouse with no DPI control, since the DPI is otherwise the pointer's speed. They're always in reach; the rest are disclosures in the same group.
- **Scrolling** (closed, it says the scroll speed: "1.0×"): "Scroll speed", "Thumb wheel speed", "Smooth", "Reverse direction", and on the MX Anywhere 3S holding Back or Forward to scroll sideways. Speeds read as multiples of normal. A note under the rows, with no rule above it, says what the names don't: that the speed is shared while two mice show, and how holding a button to scroll works.
- **Wheel & Panel** ("Wheel" on a mouse with no panel; closed, it says how the wheel turns: "Smart"): "Scroll wheel" is one choice of three, Clicks, Smart or Spins, with a line saying what the chosen one does. "Flick speed to spin" shows only for Smart, "Click strength" for all but Spins, and "Thumb panel firmness" where there's a panel.
- **Advanced** (closed, it says nothing): "Finer scroll steps" and "Report rate".

A small borderless Reset sits beside a value that has a default and isn't on it. While an app's profile is open on the MX Master 4, a group titled "Scrolling in <App>" comes first, with the same words and a note that it's in effect while that app is in front and Emmex is running; All Apps follows under its own title, so it's plain which settings are the app's and which are everyone's. A setting the mouse doesn't have is left out, and so is a disclosure with none. While the mouse is asleep, what's stored on the mouse can't be changed.

### Battery Line
The connected mice's batteries, in callout and secondary: the mouse symbol and the meter for one mouse, a short name each ("Master 4", "Anywhere 3S") for two, spread to either side. Both mice count, even one the window leaves out. Under 15% and not charging, a mouse turns to primary text on a red capsule and says "Low" ("Battery low" when it's alone), so it doesn't rely on colour; with two mice the low one drops its bar to make room. Not a button.

### More Button
The quietest thing in the panel: the `ellipsis` symbol in secondary, no border, at the trailing end of the battery line, its dots in line with the trailing edge of the card's contents. It repeats the icon's right-click menu for anyone who wouldn't find it, or can't right-click. Labelled "More" for VoiceOver.

### Floating Preview
MXBar's own window, so it stays out of screenshots and screen sharing, with the feel of the system's picture in picture. A borderless always-on-top panel with 16 pt continuous corners, filled edge to edge by the video (aspect fill).
- **Buttons:** round regular glass, 10 pt in from the edges and 8 pt apart, fading in over 0.15 s on hover: Close at the top leading corner, Mirror and Grid (`squareshape.split.3x3`, the same symbol as the camera page) at the bottom trailing one, tinted with the accent when on. They work on the first click, and are VoiceOver actions on the preview.
- **Dragging:** from anywhere in it, buttons included, once the pointer has moved 3 pt; less is a click.
- **Snapping:** let go, it springs (0.4 s, bounce 0.15) to the nearest corner, 20 pt in from what windows can use of the screen. A flick chooses the corner: where it would be 0.3 s on, at its speed over the last 0.1 s. It goes straight there under Reduce Motion. "Snap to screen corners" in Settings is on by default; off, it stays where it's dropped.
- **Resizing:** from its edges, always in the stream's shape, no smaller than 200 by 112 pt.

## Do's and Don'ts

### Do:
- **Do** let the device fill the window: its name on a tab, its connection and battery in the toolbar's status.
- **Do** treat the key light as part of the camera: everyday controls in the panel, the curve and set-once options in the camera's Light section.
- **Do** put settings in content-sized glass panels (16 pt continuous corners) with hairline rows and primary text.
- **Do** keep colour to state: green, amber (<30%), red (<15%) for battery; yellow for problems; the accent for selection and controls. The light's own colours stay on the light's controls.
- **Do** use SwiftUI text styles and `.monospacedDigit()` on every changing number.
- **Do** show asleep, disconnected and agent-not-running as plain, honest states with a next step.
- **Do** show the key light's values as what MXBar last sent, or would send. The light never reports back, so never call it connected or its values current.
- **Do** keep the camera's picture whole and in place while the panels scroll.
- **Do** keep motion short and functional: 0.15 to 0.2 s ease-out fades for the menu bar panel, hover controls, hints, disclosures and the banner; 0.25 s for the inspector sliding; 0.3 s for the picture coming up and for battery changes, with the percentage rolling as a numeric transition. The floating preview's spring is the one bounce. Movement stops under Reduce Motion.
- **Do** say when the camera is streaming: "Live" while MXBar previews it, "In use by another app" otherwise, with the red dot in the toolbar's status and under the menu bar panel's picture, and ◉ on the camera's tab. The menu bar icon says it with a red centre, whoever has the camera.

### Don't:
- **Don't** give the key light a page or a tab. Its Settings section holds only the city and the channel.
- **Don't** use the capsule slider or the temperature gradient for anything but the key light.
- **Don't** crop a render, or use photos of the devices.
- **Don't** put device rows, renders, camera controls or mouse settings in the menu bar panel, or more than one line about a problem.
- **Don't** put glass or a material inside the inspector, or use glass in the window for anything but the inspector, the Editing menu, the bottom bar, the banner and the toolbar.
- **Don't** put borders or shadows on panels or cards, or use a full-width grouped Form for device settings (the small Settings window is the one place a grouped Form belongs).
- **Don't** colour anything for decoration, or use a state colour for a control. The temperature gradient is information, not decoration.
- **Don't** add custom fonts or fixed text sizes.
