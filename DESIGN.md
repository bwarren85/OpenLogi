---
name: MXBar
description: A native macOS menu bar app and window for an MX Master 4, an MX Anywhere 3S, an MX Brio and a Neewer GL25B key light.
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
  header-name:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "40px"
    fontWeight: 700
  header-value:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "20px"
    fontWeight: 400
    fontFeature: "\"tnum\""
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
  preview: "8px"
  card: "12px"
  tile-30: "8px"
  tile-52: "14px"
  capsule: "999px"
spacing:
  hairline-row: "6px"
  flow: "6px"
  panel: "10px"
  card: "12px"
  card-page: "14px"
  stack: "16px"
  page: "24px"
components:
  card:
    backgroundColor: "{colors.card-fill}"
    rounded: "{rounded.card}"
    padding: "12px"
  settings-card:
    backgroundColor: "{colors.card-fill}"
    textColor: "{colors.label}"
    rounded: "{rounded.card}"
    padding: "14px"
  device-tile-present:
    backgroundColor: "{colors.accent}"
    textColor: "#FFFFFF"
    rounded: "{rounded.tile-30}"
    size: "30px"
  device-tile-absent:
    backgroundColor: "{colors.quiet-fill}"
    textColor: "{colors.label-secondary}"
    rounded: "{rounded.tile-30}"
    size: "30px"
  chip:
    backgroundColor: "{colors.quiet-fill}"
    textColor: "{colors.label}"
    rounded: "{rounded.capsule}"
    padding: "4px 10px"
  chip-selected:
    backgroundColor: "{colors.accent}"
    textColor: "#FFFFFF"
    rounded: "{rounded.capsule}"
    padding: "4px 10px"
  menu-row-hover:
    backgroundColor: "{colors.card-fill}"
    rounded: "{rounded.row}"
    padding: "5px 6px"
---

# Design System: MXBar

## Overview

**Creative North Star: "The Device's Own Page"**

MXBar looks like an app Apple might have shipped for these four devices. Everything is system material, SF Pro and native controls (switches, sliders, segmented pickers, pop-up menus); the identity comes from structure, not from ornament. In the window every surface leads with the device: Logitech's render of it, its name, how it's connected and how charged it is. The menu bar panel leads with the camera's picture instead, because it answers one question: how do I look? Settings follow in cards sized to their content, never the stock full-width grouped Form.

Density is calm and Mac-sized: 13 pt body, 16 pt between cards, 24 pt page margins. The menu bar panel is a fixed 360 pt column: the live picture, the key light's controls, and the connected mice's batteries. Colour is withheld almost everywhere, so when it appears (a green battery, an amber one, a yellow warning) it means something.

The rendered values below are the dark appearance. Light appearance and the user's chosen accent come for free from the semantic SwiftUI styles; the semantic style is normative, the hex is its dark rendering.

**Key Characteristics:**
- System materials, SF Pro and native controls only.
- In the window the device's render is the one image, with the symbol tile standing in until it's fetched. In the panel the one image is the live picture.
- Content-sized cards on a quaternary fill: no borders, no shadows.
- Colour carries state; the system accent carries controls and selection.
- Numerals are monospaced so changing values don't shift.

## Colors

A neutral system palette with one user-chosen accent and a small set of state colours.

### Primary
- **System Accent** (`Color.accentColor`, dark default #0A84FF): selected chips, the selected segment, switches and slider fill, present device tiles (as `accentColor.gradient`), the leader line of the open button callout. Follows the user's macOS accent setting.

### Secondary (state only)
- **Charged Green** (`.green`): battery 30% and over; the connected dot in a device header.
- **Running-Low Amber** (`.orange`): battery under 30%.
- **Nearly-Empty Red** (`.red`): battery under 15%, and a 22% red capsule behind a mouse that low in the menu bar panel; also the live dot while the Brio is streaming (to MXBar or another app).
- **Warning Yellow** (`.yellow`): the triangle on problems (agent not running, a failed write, the panel's warning line).

### Neutral
- **Card Fill** (`.fill.quaternary`): every card's background, and the panel's warning line, which lightens to the quiet fill on hover.
- **Quiet Fill** (`.fill.tertiary`): unselected chips, the battery track, absent device tiles.
- **Label** (`.primary`) and **Secondary Label** (`.secondary`): names and values; status lines, notes, captions, percentages. `.tertiary` is the disconnected status dot.

### Named Rules
**The State-Only Rule.** Colour other than the accent appears only to report state: battery level, connected, live, problem. Nothing is coloured to decorate.

**The Accent-for-Choice Rule.** The accent marks what is selected or adjustable (chip, segment, switch, slider, a present tile). It never marks a status.

## Typography

**Font:** SF Pro, through SwiftUI text styles only (no fixed point sizes for text, so Dynamic Type and the system scale hold).

**Character:** One family, weight and size do the work; monospaced digits wherever a number can change.

### Hierarchy
- **Header name** (system 40 pt bold, one line, shrinking to 60% before it truncates): the device name in a page header, as tall as the render beside it, as Options+ heads a device.
- **Header value** (`.title3`, 20 pt, monospaced digits): the page header's status area on the trailing side: status dot, state in secondary, transport badge, then the battery.
- **Card title** (`.headline`, 13 pt semibold): settings card titles, notice titles, "Key Light" in the menu bar panel.
- **Body** (`.body`, 13 pt): row names, the panel's warning line, values (values in secondary label, monospaced digits).
- **Note** (`.callout`, 12 pt, secondary): card notes, the preview's resolution note; in the menu bar panel, the capsules over the picture (primary text), the battery line and the light's problem line.
- **Caption** (`.caption`, 10 pt, secondary): a callout's control name.

### Named Rules
**The Steady Numbers Rule.** Every live number (battery, DPI, slider values, zoom, shortcut labels) uses `.monospacedDigit()`.

## Layout

- **Menu bar panel:** fixed 360 pt wide, 10 pt padding, 10 pt between blocks, as tall as its content. Order: the live picture (16:9, the panel's full width), the Key Light card, a warning line (only when there's a problem), then the battery line (only when a connected mouse reports one) with the More button at its trailing end. The More button is always there, on its own when no mouse shows. No footer. Everything outside a card is inset 12 pt, so its text lines up with the cards'. The picture starts when the panel opens and stops when it closes. No camera controls and no mouse settings: those are in the window.
- **Main window:** a `NavigationStack` that opens on the home page of device cards, centred with up to 1080 pt of content; a device page pushes over it with the standard back button. The mouse page's window title is removed from the toolbar; the device header is the title. On a mouse page at least 900 pt wide, the header, profile bar and button map stay put on the left while a 380 pt settings column scrolls on the right; narrower, everything stacks.
- **Device page:** a scrolling column, 24 pt padding, 16 pt between cards, capped at 1040 pt wide and centred. Mouse pages go two columns at 820 pt and up: pointer and haptic panel left, scroll wheel and scrolling right on the MX Master 4; pointer and scrolling left, wheel and horizontal scrolling right on the MX Anywhere 3S, so the columns come out even.
- **Camera page:** the header, any problem and the preview card form a stage that does not scroll; only the controls scroll. At 820 pt and up the stage sits left and a 380 pt controls column scrolls on the right; narrower, the preview (max 280 pt tall) sits on top, a divider below it, the controls scrolling underneath.
- **Inside cards:** 4 pt stack, each row padded 6 pt vertically with a hairline divider between rows; rows put the name leading and the control trailing (12 pt minimum gap, 22 pt minimum height). Slider rows put name and value above the track.
- **Wrapping choices** (chips) use a flow layout with 6 pt spacing.

### Named Rules
**The Getting-Ready Rule.** The menu bar panel holds only what helps before or during a call: the picture, the light, and a battery about to matter. A missing camera or dongle keeps its place as one quiet line, because its absence answers the question; a missing or sleeping mouse is left out. Problems are one line that opens the home page, where the whole story and the buttons are.

**The Pinned Preview Rule.** On the camera page the preview never scrolls away; controls scroll beside or beneath it so every change is seen as it's made.

## Elevation & Depth

Flat. Cards sit on the window or panel material and are separated by a quaternary fill, not by shadow or stroke. The only floating layers are system ones: `.regularMaterial` capsules for the camera status and Pop Out button over the menu bar panel's picture, the hover controls on the floating preview and the "zoom in first" hint over the camera preview. The single drawn shadow is a 1 pt legibility shadow under the charging bolt inside the battery bar.

### Named Rules
**The No-Lift Rule.** Cards never cast shadows or carry borders; depth comes only from system materials on transient overlays.

## Shapes

Continuous (squircle) corners throughout. Cards, and the picture and warning line in the menu bar panel, 12 pt; the camera page's clipped video preview 8 pt; device tiles at 27% of their size (about 8 pt at 30 pt, 14 pt at 52 pt). Chips, the battery bar and material overlays are capsules.

## Components

### Device Render
Logitech's render of the device, fetched at runtime into MXBar's cache: the top-down view for a mouse, in the colour the mouse reports (graphite until it reports one); the front view for the MX Brio, which is graphite. Scaled to fit, never cropped, at 210 pt tall on home cards (the Brio held to 210 pt wide so it weighs the same as the mice) and 64 pt in page headers (the Brio up to 132 pt wide). Dimmed to 55 to 60% while the device isn't connected. Hidden from accessibility. When no render is cached the device's SF Symbol stands in.

### Device Tile
A rounded square in the device's SF Symbol at half the tile's size, medium weight. Present: accent gradient, white symbol. Absent: quiet fill, secondary symbol. Stands in at 52 pt in a page header until the device's render is cached. The menu bar panel shows neither. Hidden from accessibility (the name beside it speaks).

### Button Map
A mouse's side render, centred, with a callout per button in a column either side at the button's height, pushed apart so none overlap. Each callout is a plain button drawn as a black tag, as Options+ labels its buttons: black fill, 6 pt corners, a 1 pt white 14% border, 10 by 7 pt padding, and dark-mode text in light and dark mode alike, so it reads the same over pale and graphite renders. Inside: caption control name, then the action in body text (two lines; four for a gesture button, whose directions are listed with SF Symbol arrows). Leader lines run from callout to button: a 1 pt white line over a 3 pt dark halo, ending in an 8 pt white dot with a dark ring, so they read on pale and graphite renders; accent while hovered or open. Hover or an open popover turns the tag's border to a 1.5 pt accent line; the cursor is a pointing hand. Left and right click aren't shown: they always click, so MXBar doesn't offer to change them. In an app profile, buttons that follow All Apps dim to secondary text and changed ones carry a tinted "Only in <app>" line, with a one-line legend under the profile bar.

### Action Inspector
A 340 pt popover from the callout: headline control name, then one row per slot (Press, Hold, a row per gesture direction, Turn up and Turn down for the thumb wheel) with a pop-up menu of actions on the trailing side, a switch for gestures where the button supports them, a Reverse direction switch for the thumb wheel (it swaps the Turn up and Turn down actions; disabled unless they're Scroll Left and Scroll Right), and Reset to Default (Same as All Apps in a profile). The action menu leads with Do Nothing, then a submenu per category, then Custom Shortcut…, which records a key combination and shows it as ⌃⌥⇧⌘ glyphs while held; a key MXBar can't send keeps the recorder open with the reason.

### Transport Badge
How a connected mouse reaches the Mac, after its status: the Logi Bolt mark (traced from upstream's `bolt.svg`, drawn as a SwiftUI shape in the text's colour, 11 pt on home cards, 15 pt in page headers, labelled "Logi Bolt" for VoiceOver and on hover), or the Bluetooth mark, drawn the same way as a 2.2-unit stroke on a 24-unit grid (SF Symbols has no Bluetooth glyph for apps) and labelled "Bluetooth".

### Battery Meter
Percentage (monospaced, secondary) then a capsule bar: track in quiet fill, fill in green, amber or red by level, minimum 4 pt so empty still shows. Bar 26 pt long in the menu panel, 34 pt in headers, height 38% of its length. A white bolt overlays it while charging. Reads as one accessibility element.

### Cards
- **Card:** content-sized, card fill, 12 pt corners, 12 pt padding (14 pt on pages, 10 pt for the home page's permission and login item notices and the camera page's preview).
- **Settings Card:** headline title with no symbol (the device is the only image), hairline-split rows, optional callout note in secondary text.
- **Notice Card:** why a page is empty and what to do; symbol, headline, secondary message, and a button when one click fixes it (Open Bluetooth Settings for a missing MX Anywhere 3S). Yellow symbol only for real problems.
- **Problem Banner:** yellow triangle, message, small Dismiss button, in a card.

### Chips
Capsule buttons for camera profiles and DPI presets: 10 by 4 pt padding, quiet fill and primary text at rest; accent fill and white text when selected, with the selected trait for accessibility. Unselected chips darken to `.fill.secondary` on hover; selection changes ease over 0.15 s. "Custom" shows as a selected, inert chip when no profile matches.

### Inputs / Fields
Native controls only, small control size inside cards (sliders stay regular in the menu bar panel and Settings): `.switch` toggles, sliders without tick marks (values snap in code), segmented pickers for the field of view and wheel mode, pop-up menus for resolution, frame rate, report rate and anti-flicker, button-style "Auto" toggles beside sliders. While Auto is on its slider is disabled but keeps its value and position, showing what the camera had chosen at the last read (not polled, since every read seizes the camera); a slider another Auto sets, such as Gain under auto exposure, shows a secondary "Auto" label instead of a toggle. Live sliders write to the device while dragging and save on release; the key light's also send and save each step made from the keyboard or VoiceOver, which has no release. Every control shows a mini spinner beside it while its own write is in flight.

### Navigation
The window opens on a home page, its title hidden like a device page's and a Settings gear (`SettingsLink`) at the trailing end of the toolbar, so the title bar is the same height on every page and the window controls never move; the scroll edge band is hidden so the page reads as one surface. It leads with a header laid out like a device page's: MXBar's icon at 64 pt, its name, and how many devices are connected; a notice sits under it when the agent isn't running. One card per device (the render, name in title 3 semibold, a status dot and one secondary line), 300 pt wide, in one row centred in the space below, stacking into a column when the window is too narrow for the row. A card is a plain button with the card fill, lightening to tertiary on hover while its render scales to 103% (not under Reduce Motion). A device MXBar can't find has no page: its card is disabled and its line says what to do ("Not found. Check the Bolt receiver."). Clicking any other opens the device's page in a navigation stack with the standard back button; ⌘0 returns home and ⌘1 and ⌘2 open a page directly. A click on the menu bar icon opens the panel; a right click or Control-click opens a menu with Open MXBar, Settings… (⌘,) and, below a separator, Quit MXBar. The panel's More button opens the same menu. Open MXBar shows the window on whichever page it was; the panel's warning line shows it on the home page.

### Device Header
Render (64 pt tall), header name, and a status line with a 7 pt dot (green when connected, red while the camera is live, tertiary when not) and secondary text; battery meter trailing when known. Combined into one accessibility element.

### Panel Picture
The live preview at 16:9 with 12 pt corners. Over its bottom edge, 8 pt in, two regular-material capsules (`.callout`, 9 by 4 pt padding): the camera's status at the leading side (red dot, then "Live" or "In use by another app"; absent until the camera is running) and Pop Out at the trailing side (`pip.enter`, with the shortcut in secondary; Put Back and `pip.exit` while the floating preview is up). When there's a reason for no picture, such as no Camera access, the preview explains it and nothing is drawn over it. With no Brio, a card with the `web.camera` symbol and one or two short lines takes its place, and the light stays usable.

### Key Light Card
The only adjustable thing in the panel, 12 pt between rows: "Key Light" in headline with a switch, the Brightness (1 to 100%) and Temperature (2900 to 7000 K in steps of 100) sliders 10 pt apart, a divider, and a "Turn on with the camera" switch. In Auto the values read "Auto · 42%" and "Auto · 4300 K"; moving a slider takes over, and a small Auto button beside its value goes back. The brightness value's tooltip, and its slider's VoiceOver value, say whether the room sensor or the time of day sets it; a sensor that fails adds nothing else here. With "Adjust brightness automatically" off in Settings, the brightness row has no Auto, only its level. While the light is off both sliders stay usable and their tracks go grey. A change the dongle refused shows as a yellow triangle and a secondary note under the sliders. Without the dongle the card is one line, "Key Light" and "Dongle not plugged in". The set-once options are two sections of the Settings window. Key Light: the "Adjust brightness automatically" switch, day and night brightness, day and evening temperature, location, channel. Room Sensor: the "Use the room sensor" switch, the shortcut's name with its last error in a secondary note under it, and, while the switch is on, a Dim room and a Bright room row, each a brightness slider with a small lux field before its value. The Room Sensor switch and both sections' brightness sliders are disabled while brightness isn't automatic; the shortcut's name always stays editable. The Settings window is 460 by 680 pt and scrolls.

### Warning Line
The panel's one mention of a problem: yellow triangle, a few words on one line, a trailing chevron, on the card fill with 12 by 9 pt padding. Only the first problem shows, causes before effects. The whole line is a button that opens the home page.

### Battery Line
The connected mice's batteries, in callout and secondary: the mouse symbol and the meter for one mouse, a short name each ("Master 4", "Anywhere 3S") for two, spread to either side. Both mice count, even one the window leaves out. Under 15% and not charging, a mouse turns to primary text on a red capsule and says "Low" ("Battery low" when it's alone), so it doesn't rely on colour; with two mice the low one drops its bar to make room. Not a button.

### More Button
The quietest thing in the panel: the `ellipsis` symbol in secondary, no border, at the trailing end of the battery line, its dots in line with the trailing edge of the card's contents. It repeats the icon's right-click menu for anyone who wouldn't find it, or can't right-click. Labelled "More" for VoiceOver.

### Floating Preview
A borderless always-on-top panel filled edge to edge by the video (aspect fill). Mirror and grid (`squareshape.split.3x3`, the same symbol as the camera page) toggles appear on hover in a regular-material capsule at the bottom trailing corner, fading in over 0.15 s.

## Do's and Don'ts

### Do:
- **Do** lead every device surface in the window with its render (or its tile until the render is cached), name, connection and battery.
- **Do** put settings in content-sized cards (12 pt continuous corners, quaternary fill) with hairline rows.
- **Do** keep colour to state: green, amber (<30%), red (<15%) for battery; yellow for problems; the accent for selection and controls.
- **Do** use SwiftUI text styles and `.monospacedDigit()` on every changing number.
- **Do** show asleep, disconnected and agent-not-running as plain, honest states with a next step.
- **Do** show the key light's values as what MXBar last sent, or would send. The light never reports back, so never call it connected or its values current.
- **Do** keep the camera preview pinned while controls scroll.
- **Do** keep motion short and functional: 0.15 to 0.2 s ease-out fades for hover controls, hints and the live dot; 0.3 s for battery changes, with the percentage rolling as a numeric transition.
- **Do** say when the camera is streaming: "Live" while MXBar previews it, "In use by another app" otherwise, with the red dot, in the header, home card and over the menu bar panel's picture.

### Don't:
- **Don't** crop a render, or use photos of the devices.
- **Don't** put device rows, renders, camera controls or mouse settings in the menu bar panel, or more than one line about a problem.
- **Don't** put borders or shadows on cards, or use a full-width grouped Form for device settings (the small Settings window is the one place a grouped Form belongs).
- **Don't** colour anything for decoration, or use a state colour for a control.
- **Don't** add custom fonts or fixed text sizes.
