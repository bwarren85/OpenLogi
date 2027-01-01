# Phase 14.2: final camera reliability and merge preparation

Started 2 Jan 2027 from `979d963f` (the commit reviewed) plus `ab08d320`, one commit of documentation. Swift app, tests and documents only. No redesign, nothing under `crates/`, no merge, no install, no launch.

## The findings, checked against the code

| # | Finding | Verdict |
|---|---|---|
| 1 (P2, blocks the merge) | Queued rename, delete and preview preference can reach another camera | **Confirmed.** `rename_profile`, `delete_profile` and `set_preview_mode` each call `connected_brio()` when they run, and save under `config_key`, which holds the camera's USB serial. Phase 14.1 exempted the first two, and the third was never checked before its call |
| 2 (P2) | A waiting wheel zoom undoes a newer change | **Confirmed.** Its ticket is still good on the same camera. Applying a profile had a second fault beside it: a zoom still gliding went on being sent after the profile |
| 3 (P2) | An older panel restores the old preview preference | **Confirmed**, reachable: Format doesn't wait for the camera to be read, and every panel set the preference. The reverse too: a pick whose save failed or was dropped stayed in memory |
| 4 (P3, latent) | A failed corrective read leaves hold-to-scroll stale | **Confirmed.** The bridge reports mice only when they change, and `seen` skips a report with the same revision |
| 5 (P3) | Resolution enabled with nothing to choose | **Confirmed** |
| Startup interval | Formats are looked up after the last look at who has the camera | **Confirmed**; can move before it |
| Found on the way | A pick made with no preview showing would have kept its permission for the next automatic start | Not reachable from the interface today; closed, as the state moves to a tested type anyway |

## What changes

1. Every queued call checks its connection right before the bridge. An obsolete one is dropped, whatever it was for.
2. `CameraModel` counts what sets the zoom. The wheel's zoom is saved only if nothing has set it since. A profile also ends any glide.
3. The preference has one owner that knows what's saved and which pick is the latest. A panel asked for before the latest pick doesn't change it; a pick that fails or is dropped gives way to what's saved.
4. The link remembers that the settings on show are older than a button change until a read asked for afterwards answers. Until then, the next report of the mouse reads it again: one read a report, and none for a mouse without the setting.
5. The menu is enabled by the sizes it lists.
6. The format and frame duration are found before the last look.

Tests run on a stand-in bridge that keeps a saved configuration per camera.

## Acceptance

- A call waiting for one camera changes nothing saved for another, or for the same one after it has been away.
- No older zoom or preference replaces a newer one.
- Each substantive fix has a test that fails with its defect put back on its own.
- All tests and a Debug build pass on the final tree; nothing under `crates/` changes.
