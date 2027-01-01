# Desk checks still to do

Everything in the "First light" redesign (Phases 11 to 14.1) that only a hand on the real hardware can confirm, in one place. **Tick them here**; the lists at the ends of the phase plans are where they came from and are no longer kept up. Checks that said the same thing are merged, and "920 pt" is 1060 where Phase 14 changed it.

Put off on 2 Jan 2027: away from the desk, with nothing plugged in. The installed Emmex is this branch at `979d963f`, so there's nothing to install unless the code has changed since.

If one fails, note its number, what you saw and the exact words of any message.

## A. Before merging

Needs the KVM, the MX Brio and a FaceTime or Zoom call. Keep Logi Options+ closed. If one fails, don't merge.

- [ ] **A1.** In the camera page, Frame, choose 4K and close the window. Start a call at another resolution, such as 1080p. *The call's picture is normal.*
- [ ] **A2.** Open the camera page during the call. *The call's picture doesn't jump, freeze or change shape. The note under Format says the preview kept its resolution.*
- [ ] **A3.** Still in the call, switch the KVM away and back and open the camera page as soon as the Brio returns. *Once the call has its picture back it doesn't change again. The note says the resolution was kept, or that Emmex couldn't tell.*
- [ ] **A4.** End the call and close the window. Open the camera page and start the call's video within the same second. Five times, with slightly different timing. *The call never changes resolution after its picture appears.* Write down how many of the five failed.
- [ ] **A5.** During a call, pick another resolution in Emmex. *It changes in the call too; or Emmex says it couldn't take hold of the camera, and nothing changes.*
- [ ] **A6.** With nothing else using the camera, open the camera page. *The preview starts at your saved resolution within a second or two.*
- [ ] **A7.** Zoom in, hold and drag the picture, and switch the KVM away and back without letting go. Move a little more, then let go. *The saved framing returns, and stays.*

## B. Camera

Needs the Brio; some need the KVM.

- [ ] **B1.** Zoom with the wheel and switch the KVM at once. *The saved zoom comes back.*
- [ ] **B2.** Zoom in, drag the picture, press ⌘W before letting go. Reopen, then KVM away and back. *The framing you dragged to returns.*
- [ ] **B3.** In Image, drag a slider and press ⌘W before letting go. Reopen. *The slider is where you left it.* (Not known; say what happens.)
- [ ] **B4.** Pinch the picture and press ⌘1 mid-pinch. Come back and pinch again without moving the pointer. *It zooms.*
- [ ] **B5.** KVM away and back with the camera page open. *The settings empty, then fill again, with no old values and no error left. The bottom bar is back at its full height at once.*
- [ ] **B6.** Frame: field of view, zoom, pan, tilt, Reset Framing, drag and scroll on the picture, the 4K warning.
- [ ] **B7.** Pick a resolution and frame rate before the settings have finished reading.
- [ ] **B8.** Image: exposure and white balance from automatic to by hand and back, the rows that depend on them dimming, anti-flicker.
- [ ] **B9.** Change section, and hide and show the panels (⌃⌘I). *The picture never flickers or restarts.*
- [ ] **B10.** Choose a saved profile of your own, then a built-in one. *The save line comes and goes; the picture doesn't change size.*
- [ ] **B11.** Scroll a section. *A hairline appears under the picker. Dragging a slider or curve point doesn't scroll.*
- [ ] **B12.** Under 920 pt wide with the picture live. *The part under the inspector is dimmed and its text readable.*

## C. Key light

Needs the light's dongle. C5 and C6 need the KVM too.

- [ ] **C1.** Hold a point on the curve and drag it, press Escape, keep dragging, let go. Press ⌘Z once. *The point goes all the way back.*
- [ ] **C2.** Drag a point and, still holding, press ⌘1. Come back. *The curve is as you left it, Edit says Undo Move Point, and it survives a relaunch.* Drag a point's own brightness slider and press Escape: *that's saved too.*
- [ ] **C3.** The levels and Use Auto in the Light section. Hold a level well off the curve for 10 seconds, then Keep, then Undo. *The light follows, and changing section sends it nothing.*
- [ ] **C4.** Select a point, then change section and come back, and hide and show the panels. ⌘Z and ⇧⌘Z from Frame and from Image.
- [ ] **C5.** KVM away with Frame showing. *The inspector goes to Light, the picker dims, nothing jumps.* Back without touching the light: *Frame returns.* Away again, move a level or point, back: *Light stays.* Away with the light set by hand and "Turn on with the camera" on: *the light goes dark after its wait, and Frame still returns.*
- [ ] **C6.** Ask "Reset Curve…" with the camera away, then switch the KVM back with the question still open.

## D. Menu bar panel

Needs the Brio and the dongle.

- [ ] **D1.** Open it twice. *"Starting camera…", then the red dot and "Live", nothing over the picture, the same height throughout.* Does it open as fast as it used to?
- [ ] **D2.** Open it during a call. *"In use by another app".*
- [ ] **D3.** Pop Out and Put Back, from the button and the shortcut.
- [ ] **D4.** Close it while live. *It keeps saying "Live" as it fades.*
- [ ] **D5.** Move the brightness only. *Use Auto appears beside it alone, and the line says "Manual until the light turns off".* Does the panel growing under the drag feel right?
- [ ] **D6.** Light off, move the temperature. *"Levels for next time", and it stays off.* Then the brightness: *it comes on.*
- [ ] **D7.** Hold a level well off the curve for 10 seconds: Keep, then Undo.
- [ ] **D8.** Switch the KVM away and back with the panel in use.
- [ ] **D9.** On a second display, and with the icon at the right-hand end of the menu bar.

## E. MX Master 4

Needs the mouse; E11 needs the KVM.

- [ ] **E1.** Click each dot and each label. *The same editor opens, anchored to the label; line, dot and label light together.*
- [ ] **E2.** Change a button in All Apps and try it on the mouse. Reset to Default.
- [ ] **E3.** Editing › Safari: *"Safari only" on the right buttons.* Change one, then Same as All Apps.
- [ ] **E4.** Change a button in Safari, at once choose another app, then Safari again. *A spinner, then Safari's buttons with the change, never old ones.*
- [ ] **E5.** Give an app its own press on a button with a hold or swipes. *The editor says what it costs; the hold or swipes stop in that app only. Same as All Apps brings them back.*
- [ ] **E6.** An app's thumb wheel. *The editor says a turn chosen there gives the app its own wheel; choose one and both turns show as the app's.*
- [ ] **E7.** An app with scrolling only; Add App…; Remove, with its confirmation. *Choosing an app to edit changes nothing on the mouse, and scrolling follows the app in front.*
- [ ] **E8.** Give three or four thumb-side buttons gestures and make the window as small as it goes. *Labels shorten to "and 4 swipes", none overlap, each opens its editor, hovering shows all of it.*
- [ ] **E9.** Narrow the window past 1060 pt. *The settings tuck away; the mouse keeps its size. ⌃⌘I opens them over the map, and labels under them can't be clicked.* Change tab and back, or close and reopen: *tucked again.* On the camera's page: *still beside the picture until 920 pt.* Widen: *your saved choice is back.*
- [ ] **E10.** The settings: disclosures stay open after a relaunch and their closed summaries match. Tracking speed, typing a DPI, adding and removing a preset.
- [ ] **E11.** KVM away and back. *The away page, then the map, with no old app's buttons.*
- [ ] **E12.** With the mouse asleep. *Only the rows the hardware must change are dimmed.*

## F. Accessibility and appearance

F1 and F2 can be done anywhere for the mouse page and Settings; the camera and light parts need those plugged in.

- [ ] **F1.** Light appearance, a non-blue accent, Increase Contrast, Reduce Transparency and Reduce Motion, on the panel and both pages.
- [ ] **F2.** Keyboard only. Mouse page: Tab through the labels, Return opens, Escape closes with focus back on the label; after closing with a click elsewhere the old label isn't lit. Camera page: Tab through each section; Escape deselects a curve point.
- [ ] **F3.** VoiceOver. *Each label once ("Back: Browser Back, Safari only"); a shortened label in full; the editor's title; a preset's Remove action; a closed disclosure's summary; the section picker as "Section", and whether its help is spoken when dimmed.*

## G. Yours to decide

Nothing waits on these. The reasoning is in each phase's plan, under "For the owner to judge" or "Still to decide".

- [ ] **G1.** Menu bar panel: is a clear picture worth the extra row? (Phase 11)
- [ ] **G2.** "Auto" and the line under the sliders: quiet, or darker so they read more easily? (11)
- [ ] **G3.** Camera page: one tall glass inspector; the picker dimmed rather than hidden with the camera away; the save line taking 20 pt of picture; the grey Undo, + and trash icons. (12)
- [ ] **G4.** Mouse page: the settings' closed groups; "Safari only" in the accent colour; an app's press replacing that button's hold and swipes; Tab order; Escape not closing settings opened over the map. (13)
