# Emmex · First light

**A redesign proposal for the Mac at the desk.** Branch `docs/emmex-redesign`, reviewed against [31a51d00](https://github.com/bwarren85/OpenLogi/commit/31a51d0014c3378adeaeaa04093cc83b76cc299e). This directory contains the proposal and its review materials. No application behaviour has changed.

[Build handover and CLI prompt](HANDOVER.md) · [Code and verification map](CHECKS.md) · [Interactive study](concept.html)

![The proposed panel with a clear preview, camera status, light levels and battery](panel.png)

Open `concept.html` locally in a browser. It works offline. The top navigation, wallpaper, sample switches, explanatory type and illustrated face are part of the presentation. Only the panel and app window are design references for SwiftUI.

- **Menu bar** — try Starting, Shared and KVM away. Drag one level, Keep it, then Undo. Turn the light off and change temperature before brightness.
- **MX Brio** — move between Frame, Light and Image. Try the field of view, mirror, grid and inspector toggle. Light opens first in this example to show the redesign.
- **MX Master 4** — click a dot on the mouse or its label. Try changing Back for Safari, then switch to All Apps and return. The study uses an original illustration offline. Choose **Load mouse from OpenLogi** to see the actual graphite render from the public asset mirror. Only this optional action needs a network connection.

The study simulates selected interactions. Keep is accelerated, the portrait responds illustratively to the levels, and the chart, camera readings and secondary actions are layout samples. Demo values are fictional. Do not copy sample data, the simulated colour filter, HTML or illustrations into the app.

## What I would change

Emmex replaces two vendor utilities at one desk. Most days the interaction lasts seconds. The main window does the slower work of tuning a profile or teaching the light what a good afternoon looks like. Switching computers can take the Brio and Bolt receiver away together while the key light's dongle stays on the Mac. That is a normal way to use this app.

The design should answer three questions without making you test a setting to find out.

| Question | What the code does today | Proposal |
| --- | --- | --- |
| Is the picture live? | The panel overlays status and Pop Out on the image. It intentionally omits status while starting. A saved blur can be visible. | Leave the frame clear. Use a stable line below it for startup, activity and Pop Out. |
| Will this level stick? | Independent Auto labels disappear for manual changes. Keep appears only after the model decides a change is meaningful. The curve precedes the levels on the Brio page. | Give both sliders a fixed place for Auto or Use Auto. Explain the lifetime once below them. Put the same levels above the curve. |
| What will this edit affect? | The app selector and explanation sit under the map. A per-app scroll card can sit directly above global controls. The camera profile's save behaviour is in help text. | Put the mouse editing scope next to the map title, label global settings, and show when a saved camera profile takes edits. |

These are design judgements from code and the recorded [Phase 10 hardware review](../plans/phase-10.md). The earlier fixes to opening speed, resizing, KVM recovery and the blurred loading image are valuable. Keep them. There is no evidence here for a new dashboard, setup wizard or device picker.

## The panel

One 360 pt column. Keep the live image first, the light within immediate reach and battery information quiet until it needs attention. The main visual change is negative space inside the picture. The narrow strip under it carries the only status text, aligned with the controls below.

| Element | Specification |
| --- | --- |
| Shell | Existing regular glass, 16 pt continuous corners, 10 pt inset. A 340 pt wide 16∶9 preview with 12 pt corners. Preserve the full frame. |
| Status strip | 36 pt minimum, 8 pt side insets, callout text. Leading status and trailing `pip.enter` Pop Out or `pip.exit` Put Back. Show the assigned shortcut if it fits, then drop the shortcut, then use a labelled icon button. Keep the status readable. |
| Light | One quaternary fill, 12 pt padding and corner radius. Key Light and native power switch, then Brightness and Temperature. SF Symbols are secondary to the names. Name leading, mode and monospaced value trailing, 26 pt capsule track below. Reserve the taller mode button's height even for the Auto label. |
| Feedback | One short line below both tracks. A delivery failure gets its own first line. Keep the warning about the agent separate, immediately above the battery line. Grow down from the icon. |
| Bottom line | Keep the existing battery logic and More menu. More remains available even with no batteries. Keep right-click and Control-click on the status item. |

**Writing the state.** Lead with “Starting camera…” during preview startup. The red dot accompanies the existing positive stream label, never the saved blur alone. Keep the existing denial and permission actions in the frame. With the light off show “Levels for next time”. With any manual level on show “Manual until the light turns off”. A real Keep offer or receipt replaces this hint. Keep its existing specific wording, whole-night behaviour and Undo. The model decides when these appear. A failed send must never look like confirmed delivery. Explain in help that the values are what Emmex sends, since this light has no readback.

The cost is about one extra row of height. On short displays drop optional hints before hiding a control. If still too tall, bound the content to the available screen and allow vertical scrolling. Check the rightmost icon and a second screen before shipping.

## Brio

![Brio with the light controls and day curve together](brio.png)

Give the existing 360 pt inspector a native segmented control at its top. Keep the selector in reach while its contents scroll. The video, toolbar, notices, profiles and picture controls stay put. A person coming from the panel already knows where the light levels are.

| Section | Content, in order |
| --- | --- |
| Frame | Field of view, zoom, pan, tilt, reset, resolution and frame rate. Preserve capability checks, the slow-link note and the warning about other apps. |
| Light | Present levels and Keep, Turn on with the camera, Through the day with add and Undo, chart, point editor or hint, Reset Curve. When a point is selected title its editor with its time so its sliders cannot be mistaken for the present levels. |
| Image | Exposure including gain and flicker controls, Colour, Focus. Preserve automatic modes, dependent disabling and hardware-specific omissions. |

Default to Frame on the first intentional camera visit. Retain the user's choice for this window. While the camera is missing, show only Light and explain why the preview is absent. Return to the previous selection on reconnect unless the user has engaged with Light in the meantime. A camera read in progress must leave Light immediately available. Do not clear a selected curve point on a tab change.

Keep the existing bottom bar. When a user-saved camera profile is selected, give it a callout line such as “Camera changes save to Desk”. Never imply that lighting or preview-only choices belong to that profile. Built-ins can transition to Custom. Preserve the compact profile menu and profile actions.

## Mice

![MX Master 4 with seven button callouts around the mouse and Safari selected](master.png)

**The mouse image is the main control for mapping buttons.** Keep the existing cached side render and leader lines. Clicking a dot or the corresponding label opens the same control-specific popover. Hovering or focusing a label highlights its line and dot. Escape closes the editor and returns focus to the label. Put a small “Buttons” heading and the **Editing · All Apps** menu above the map. Remove the duplicate bottom selector. Show **Editing · Safari** when that profile is open. Mark overrides in words, keep inherited actions readable and give the inspector a title like “Back · Safari”. The scope is what is being edited, independent of which app is frontmost.

In the settings column, put “Scrolling in Safari” first when appropriate and “All Apps” above the global settings. Pointer stays immediately adjustable. Make Scrolling, Wheel & Panel and Advanced independent disclosures, with an accurate short summary when collapsed. Keep unsupported rows absent. Retain the original settings and reset behaviour inside each.

Keep the map at every window width. When space is tight, give it the full stage and present the settings column on demand. Only use the existing compact callout grid when no image can be loaded. Long app names truncate visually with full help and accessibility labels. The prototype’s illustration and render switch belong to the study alone. The SwiftUI app continues to load the correct device variant automatically.

## Visual boundaries

Use the current [design system](../../DESIGN.md) for everything outside these proposed changes. Keep the amber icon and status mark, system accent for interactive selection, state colours, native semantic text sizes, monospaced digits and the existing temperature scale. Use actual system materials, no glass inside glass. A single glass surface groups each inspector section with dividers and quiet fills inside. Leave the camera glow and still light at their current strengths.

Preserve the 1500 × 895 initial window, saved frame, 720 × 540 minimum, 24 pt stage margins and 920 pt transition. On narrow windows keep the camera's covered-region dimming and gesture exclusion. Keep the mouse map reachable by closing the settings overlay. Keep the panel toggle and ⌃⌘I. The browser scales for reviewing on small screens and does not specify a mobile app.

Keep the floating preview's edge-to-edge picture, controls, snapping, shortcut and existing capture protections. Keep the Settings window's General, Floating preview, Camera and Key light sections. The city search disclosure and channel stay there. No new preference, capture, account, telemetry, hardware command or background work is necessary.

**Decision for the first review** — does an unobstructed frame justify the extra status row at the actual desk? Build only that panel pass first. The main window can ship independently later.
