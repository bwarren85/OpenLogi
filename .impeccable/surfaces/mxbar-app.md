# Surface brief: MXBar app (menu bar panel, device pages, camera page, floating preview, Settings)

Mode: Operate. Audience and job: see PRODUCT.md. Scope: Phase 3b UI pass, all twelve findings of the 21 Dec 2026 critique, menu bar panel first.

## Direction contract

THESIS: Device-first and glanceable. Every surface leads with the device's live state (what it is, how it's connected, how charged, what the camera is set to), and settings follow in cards sized to their content. Refuses the stock full-width grouped Form where the device is a footnote.

OWN-WORLD: System materials and SF Pro only; numerals monospaced. Each device is shown by Logitech's render of it, fetched locally at runtime; the SF Symbol tile stands in until it's fetched. Cards: continuous 12-pt corners on a quaternary fill, no shadows, no borders. Colour carries state only: battery level (green, amber, red), live camera (red dot), problems (yellow). The system accent drives controls and the selected profile.

STORY: Glance: everything connected, charged, camera set. Act: switch the camera profile or open the preview in one click; adjust a mouse rarely, in a page that reads like the device's own.

FIRST VIEWPORT: The menu bar panel, 340 pt wide: agent state line; one row per mouse (render, name, connection, battery gauge with percent); a Brio card (render, name, live state, profile buttons, field-of-view control, preview button with its shortcut); a footer with Open MXBar, Settings and Quit.

FORM: native SwiftUI, MenuBarExtra in window style. seed: none (pinned) "Refined native: Still feels like Apple's own apps, but with device headers, content-sized cards, gauges, an accent colour used sparingly, and subtle animation." and "Rebuild the menu bar as a small panel: battery gauges, the Brio with profile buttons, and a preview button."

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
