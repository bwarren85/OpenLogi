# Phase 14.1: final corrective pass

Started 2 Jan 2027, from `785cbe78`, after an independent review of Phase 14. Swift app, tests and documents only. No redesign, nothing under `crates/`, no merge, no install.

## The findings, checked against the code

| # | Finding | Verdict |
|---|---|---|
| A | The camera can become busy between "is it free?" and the format being set | **Confirmed.** `CameraPreview.run` asked once, then took the lock, opened the session and set the format on that answer. The lock doesn't close the gap: Apple's header describes it as exclusive access to *configure* the device, and says nothing of another process starting a stream. A start without the lock had the same gap, and a failed lock is itself a sign someone else has the camera |
| B | A framing gesture can be saved to a camera connection it wasn't made on | **Confirmed.** The gestures watched a Boolean that stays true when one capture id replaces another, and the model queued writes with no check before the bridge call. Only replies were checked |
| C | Escape during a chart drag makes two Undo steps | **Confirmed.** The point editor going away finished *any* unfinished curve drag, the chart's included. Going on moving then began another |
| D | A button change made while the hold-to-scroll settings are first being read leaves them stale | **Confirmed, latent** (only the hidden MX Anywhere 3S has the setting) |
| E | Format controls after a refused preview | **Confirmed.** The frame-rate menu is enabled and empty, and the note speaks of a preview that isn't showing |

## What changes

**A.** The start becomes `PreviewStart`, an ordered procedure over a small protocol, so its order can be tested without AVFoundation. It settles who has the camera, takes the lock (three tries), opens the session, then asks **again** right before setting the format, and sets it only if the camera was free both times or a resolution was just picked. Without the lock it never starts: an unlocked session resets the camera's format, and nobody can promise the camera stays free while it does. One extra question on an ordinary start, no extra wait.

**B.** Each drag and pinch belongs to the connection it began on (`FramingGestures`' state moves to a tested type, `FramingHold`). `CameraModel` takes the connection with every live or saved change made by a gesture or slider and refuses another's. Calls waiting in its queue check the connection again right before the bridge is called.

**C.** The model tells a drag in hand from one that's over. The point editor going away finishes only its own sliders' drag. Once a drag has been finished for it, nothing more it says counts until another begins.

**D.** A change made before the first settings read has answered is owed a read, and gets it when that read shows the mouse has the setting. The MX Master 4 gets none.

**E.** What the Format menus offer and say moves to a tested type, `StreamChoices`.

**Tests.** The camera, pointer and button models join the test target and run against a fake bridge, made with the initialiser UniFFI generates for that. The tests named in the review are corrected.

## Acceptance

- Each new regression test fails with the old behaviour put back, and passes with the fix.
- `scripts/test-app.sh` and a Debug build pass on the final tree; `check_glass.py` is clean on every changed view; nothing under `crates/` changes.
- No app is launched: a Debug copy writes to the real camera when it sees it.
- What only hardware can show is listed for the desk, and the merge waits for it.
