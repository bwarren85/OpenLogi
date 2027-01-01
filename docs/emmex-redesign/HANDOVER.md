# Emmex redesign · implementation handover

Start with [First light](README.md) for the visual decisions and [Checks](CHECKS.md) for code ownership and evidence. This is a proposal. Phase 11, 12 and 13 are suggested new phases. No phase is approved by this document.

## Paste into Claude Code or Codex on the Mac

Run from the existing MXBar checkout on a clean working branch based on `origin/docs/emmex-redesign`. Keep the proposal branch intact. A new implementation branch can be called `feat/emmex-panel`. Preserve any unrelated work.

```text
Plan Phase 11 only, the Emmex menu bar redesign. Read the root CLAUDE.md,
AGENTS.md, PLAN.md and DESIGN.md, then docs/emmex-redesign/README.md,
HANDOVER.md and CHECKS.md. Inspect the actual Swift files and the panel PNG.
Reconcile changes since 31a51d00 and check whether phase 11 is still free.
Show me the proposed file changes, state table, baseline and test plan.
Call out the proposed exceptions to DESIGN.md. Wait for my approval in
plan mode. Once approved, save the agreed plan in docs/plans/phase-11.md
(or the next available number), then implement just that phase in SwiftUI.
Follow the fork workflow, make small reversible commits, run the relevant
checks and show the running Mac UI in both appearances. Record unverified
hardware cases explicitly. Stop at the review checkpoint. No install,
upstream sync, release or Phase 12 as part of this request.
```

The local Mac is the best place to build and review this. The existing Claude Code setup already brings in the fork instructions. Codex can work from the same prompt. Load the root `CLAUDE.md` explicitly in either client. It resolves the inherited upstream instructions for this fork. Follow its local skill, plan, verification and review conventions. Check the project's own deployment and signing settings before building.

## Decisions to approve

1. Move the picture overlays into a single status row and make the lifetime of light edits visible. Keep the 360 pt width.
2. Replace the long stack on the Brio page with three sections within one inspector. Lead Light with the two levels.
3. Keep the existing image-based mouse map, make its dots clickable, move the profile menu above the map and label global settings.

These are specific deltas to [DESIGN.md](../../DESIGN.md). Adopt only the approved phase's deltas in the design system with its implementation. Keep the current visual language everywhere else. Treat [PRODUCT.md](../../PRODUCT.md) as background. Its home page, macOS 26, naming and earlier Settings placement have been superseded. [Phase 10](../plans/phase-10.md) and current Swift source capture the latest layout. Keep display text **Emmex** and internal MXBar names.

## Phase 11 · Clear the picture

**Scope** — `app/MXBar/MenuPanel.swift`, `MenuPanelPreviews.swift`, `KeyLightSection.swift`, narrowly scoped support in `DesignKit.swift` if necessary, tests and the approved docs. Leave the status-item owner, camera lifecycle, automation and transport alone.

1. Capture a baseline. Run the existing tests. Compare a first open and a repeat open. Save the current panel bounds and measure time to controls separately from time to video. Stage mock states with the existing `MenuPanelLayout` video injection. Use synthetic artwork and the in-memory store. Keep any real camera images out of Git.
2. Make preview startup explicit. Today `PanelCamera.picture(status: nil)` covers both startup and running without a positive stream label. Carry a separate presentation value from `AgentModel.panelCamera` for startup. Use a **single** live video branch for all picture states including messages. Replace the bottom overlay in `PanelCameraView` with the status row, preserving `PopOut`, its shortcuts and its existing actions. Do not branch on status in a way that rebuilds `LivePreview`.
3. Refine `KeyLightLevels` once for both callers, including `LightingCard`. Keep `KeyLightSection` as owner of the power switch in the panel. Keep the separate automation switch on Brio. In `KeyLightSliders`, change the route back to Auto to “Use Auto” and reserve its geometry. Show `KeyLightProblem` when present. Prefer the model's existing `KeepLine` over the generic manual hint. A failure is independent of that hint. Keep the controls enabled while dark. Continue using the existing drag, commit and accessibility adjust closures.
4. Exercise the actual panel with no batteries, two batteries, a long shortcut, an agent warning, a failed send and Keep. Check the controls fit the visible screen. Avoid changing `PanelPlacement` unless an observed overflow requires it. Use measured available height for the short-display fallback, without a second scroll view inside the slider area. Recheck the Brio page because it shares the levels.
5. Run [the phase checks](CHECKS.md). Present the normal, startup, manual, Keep, denied and missing-device states before asking for sign-off. Record whether the added row earns its height. Stop here.

| Source | Visible result | Avoid |
| --- | --- | --- |
| First scan outstanding / absent | Existing searching / missing row, light still usable | Reporting a missing camera during the first scan |
| Preview idle or starting with camera present | Loading picture or grey placeholder, “Starting camera…”, Pop Out | Starting capture from view construction or a timer |
| Running, shared at start | “In use by another app” with stream mark | Naming another app or asserting ongoing exclusive ownership |
| Running, otherwise | Render the existing positive live label when present. Reserve the space quietly while it is nil | Inferring live solely from a saved image or a non-nil device |
| Needs access, denied, unavailable, failed | Existing actionable preview message, no redundant status or Pop Out | Drawing controls over the recovery action |
| Dongle missing | One-line light card. Camera page retains the editable schedule | A guessed power state or disabled camera |
| Manual brightness only | Brightness offers Use Auto, temperature remains Auto | Returning both levels to Auto via a one-level button |
| Manual, off, temperature adjusted | “Levels for next time”. Brightness wakes the light | Sending power on a temperature edit |
| Keep offered / kept / undone | Use existing question, receipt and Undo. Undo restores the previous curve and manual values | Writing a new schedule from the view |

“Live” is a stream indication. The capture session can report running just before the first frame is drawn. Keep the existing blurred image underneath the preview layer. Do not add a permanent sample-buffer tap or promise frame-level timing.

## Phase 12 · Brio inspector

Start only after a fresh plan and review. Work in `CameraPanelView.swift`, `LightingCard.swift`, `CameraBottomBar.swift` and the minimal shared layout in `PanelColumn.swift` or `StageScaffold.swift`. Keep other pages unchanged.

- Store the requested section and curve point selection above the parts that can disappear. Derive the effective section when the camera goes away. An explicit edit or point selection in the forced Light view should leave Light selected on return. Scope this to the window. No preference writes. Keep the curve history and Undo manager registration functional across section and visibility changes.
- Put the native picker outside the scrolling body. Allow a header slot with an empty default for mice. Preserve the existing bounds anchor, fade, material grouping and stage identity. Avoid nesting existing glass cards inside another material. Change the inspector's content alone. Never put a new identity on the stage, session, glow or preview because of section selection.
- Reuse the existing control rows. Keep `FramingCard`'s stream rows independent of the UVC read. The Frame section stays useful before controls arrive. In Light move `KeyLightLevels` ahead of the chart. Preserve the point editor, reset confirmation and all keyboard paths. In Image group the three existing sets of controls. Keep camera-specific notices visible in every section.
- Derive the save hint using the returned active ID and the matching profile's `builtin` flag. Test long profile names and the menu fallback. Keep existing save, rename and removal rules. Camera presets never drive the Neewer schedule.

Review changing sections, hiding panels, a KVM cycle during point editing and a shared call. Verify no new session, format write or light command comes from navigation alone. Stop for review.

## Phase 13 · Mouse editing scope

Work in `MousePanelView.swift`, `ButtonMap.swift` and existing design components. Keep the scope owner in `ButtonsModel` and the application switching logic in `AppScrollModel`.

- Reuse `AppProfileBar`'s menu, ordering, scroll-only profiles, Add App and confirmed removal. Present it once above loaded bindings. Clear the open action editor when the chosen app changes. `show(app:)` selects before its async read finishes. Require a matching `panel.app == buttons.app` before showing editable assignments. Show progress or retry for a mismatched result. Keep the menu reachable. The model already rejects late replies for a different app.
- Keep the actual device image at the centre of [ButtonMap](../../app/MXBar/ButtonMap.swift). Preserve the runtime render, aspect ratio and normalized markers from [art.rs](../../crates/mxbar-bridge/src/art.rs). Never port the study’s coordinates, illustration, URL or render selector. Keep the existing compact grid strictly for an unavailable render after a cache miss.
- Make the dot and its callout open the same `ActionInspector` using `editing`. Keep the popover anchored to the callout. Use the marker endpoint in the computed layout for hit testing. Enlarge the hit area without overlapping neighbours. Keep leader lines inert. Share hover, focus and selected highlighting. Provide one labelled keyboard and VoiceOver button per control. Restore focus on Escape.
- Preserve the map through resizes and inspector toggles. Below 920 pt, start with the mouse settings overlay tucked away so the map can use the full stage. Keep the existing toggle and shortcut. Treat this compact presentation as transient, leaving the saved wide-window preference untouched. While the overlay is open suppress covered targets. Closing it must restore every marker without changing the editing scope.
  - *Changed 2 Jan 2027 (Phase 14).* A mouse's page tucks its settings away below 1060 pt, not 920. With the settings beside the map at 920 pt the mouse had 124 pt and was smaller than its own labels; 1060 pt is the least that leaves it full size. The camera's page keeps 920. See `docs/plans/phase-14.md`.
- Distinguish per-app press and thumb-wheel overrides from inherited holds and gestures. “Same as All Apps” removes an override. “Reset to Default” resets a global mapping. Keep both separate from deleting a profile. Preserve the shortcut recorder and capability flags.
  - *Correction 2 Jan 2027 (Phase 14).* Holds and gestures are only inherited until the app has a press of its own. The agent then replaces the whole button with that press in the app (`Config::effective_bindings`), so a hold or swipes set in All Apps stop working there. An app's thumb wheel is saved as a pair: choosing one turn fixes the other at what All Apps had that day, and neither follows All Apps afterwards. The editor says both, before and after the choice. Don't restore the claim that holds and gestures keep following All Apps.
- Scope the scrolling override card to Master only. Label the other settings All Apps. Keep DPI typing, preset limits and context menus, Smart-only controls, capability gating, reset links and deferred writes. When a summary cannot be derived, omit it. Keep disclosure focus rings visible.

Review a saved app, an app with only scrolling, a new app without overrides, a sleeping mouse and loss of the receiver. Check every dot against the actual render at both sides of the width transition. No new supported devices.

## Release boundary

One reversible commit per step. Review the staged file list and the phase diff against its start. If a redesign depends on an agent, bridge, permission, config schema or packaging change, document the dependency for separate review. No such change is planned. Roll back a failed visual experiment by reverting its focused UI commits while retaining user preferences and device state.
