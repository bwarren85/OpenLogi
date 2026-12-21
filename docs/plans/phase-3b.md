# Phase 3b: UI pass

Saved to `docs/plans/phase-3b.md` before any code. App only (SwiftUI): no bridge or upstream changes. Native controls stay; what changes is the page around them.

## 1. Groundwork (Impeccable)
- Write `PRODUCT.md` with Impeccable's init: who MXBar is for (you, at a desk, glancing at it), what it shouldn't be (Options+'s clutter, branding), and the mode: Operate, so it stays precise rather than decorative.
- Critique every screen as it is now, from screenshots: menu bar menu, both mouse pages, the camera page, the floating preview, Settings, and the empty and asleep states. You see the findings before anything changes.
- Propose a direction in a few lines (type, spacing, how cards and accents are used, how each device is drawn) and get your OK. That becomes `DESIGN.md`.

## 2. Build
- **Device header:** a large symbol or simple drawing, the name, a connection pill (Bolt, Bluetooth, USB), and a battery gauge. It replaces the Status rows on every device page.
- **Mouse pages:** settings grouped into cards (Pointer, Haptic panel, Scroll wheel, Horizontal scrolling), with a short line saying what each does, values shown as you'd say them (1000 DPI, 3 turns/s), and DPI presets as chips.
- **Camera page:** the preview leads, large and framed. Profiles become chips, with FOV next to them, and the image controls sit in compact cards beside it.
- **Sidebar:** each device shows its battery or live state at a glance.
- **Menu bar:** a small panel rather than a text menu: both mice with battery gauges, the Brio with its profile switcher, and preview and window buttons.
- **States:** designed empty, asleep, agent-missing and error states in place of plain text rows.
- Light and dark mode, a check at the smallest window size, and accessibility labels kept.
- **Added during the build (user requests):** the menu bar panel lists only connected devices. The camera preview stays pinned while its controls scroll. A note appears when 78° or 65° is chosen at 4K, because the camera stutters there.
- **Manual framing on the preview (user request):** drag the camera page's preview to pan and tilt, pinch on a trackpad or scroll the wheel over it to zoom, and double-click it to reset. Pan and tilt go live while dragging and are saved on release, as the sliders do now; the Pan and Tilt sliders are replaced by a one-line hint, and the Zoom slider stays. The camera's pan and tilt are digital, so dragging only moves the picture once zoomed in. The floating preview keeps dragging for moving its window.

## 3. Check
- Impeccable's polish and audit pass on the finished screens. Screenshots are compared against the critique, and you review each screen.
- Code-simplifier, the Xcode builds, and the review checkpoint.

## Commits
One per screen or shared piece: `docs: plan Phase 3b`, then for example `feat(app): add the device header`, `feat(app): restyle the mouse pages`, and so on.

## Limits
- SF Symbols, or drawings made in SwiftUI. No Logitech images and no photos.
- Phase 4's mouse layouts (clickable button maps) stay in Phase 4, built in this style.

## Decisions (21 Dec 2026, approved with "Start the plan")
- Screenshots for the critique are taken with `screencapture` where macOS allows it; otherwise the user grants Screen Recording or sends them.

## Finish review (2026-12-21)

An independent review against the direction contract asked for these, all done:
- The Brio's live state (red dot, "Live" or "In use by another app") in the camera header, sidebar and menu panel, from CoreMediaIO.
- The preview shortcut on the panel's Preview button; the Brio's tile and name are a real button with hover.
- No accent icons on card titles; Scrolling sits beside the wheel on the MX Master 4 so the columns are even.
- Reset for SmartShift's free-spin threshold. DPI and ratchet force have no default the agent reports, so they have none.
- A spinner beside switches and wheel mode while they write.
- Open Bluetooth Settings on the missing MX Anywhere 3S, chip hover, battery transitions, one grid icon.
- ⌘1–3 device shortcuts were already in place.
