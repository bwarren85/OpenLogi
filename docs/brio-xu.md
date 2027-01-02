# MX Brio vendor controls

Findings from Phase 2a, gathered with `brio-xu` (`cargo run -p mxbar-bridge --bin brio-xu -- help`).

## Topology

VideoControl interface 0. Standard entities: camera terminal (unit 1), processing unit (unit 3). Extension units:

| Unit | GUID | Declared selectors | Notes |
|---|---|---|---|
| 2 | `2c49d16a-32b8-4485-3ea8-643a152362f2` | 1–6 | 7–15 answer GET_INFO too (GET\|SET) |
| 6 | `23e49ed0-1178-4f31-ae52-d2fb8a8d3b48` | 1–15 | Mostly SET-only, 512-byte payloads: firmware-update style. **Never write.** Selector 10 reads ASCII "SAV6XX" |
| 8 | `69678ee4-410f-40db-a850-7420d7d8240e` | 1, 2, 4–14 | Device information, read-only. Selector 7 is the serial number (redacted from snapshots) |
| 9 | `1f5d4ca9-de11-4487-840d-50933c8ec8d1` | 1, 2, 5–24 | Mostly GET\|SET, 1–8 bytes |
| 10 | `49e40215-f434-47fe-b158-0e885023e51b` | 2, 4–6, 8–13, 18–21 | GET\|SET |
| 11 | `ffe52d21-8030-4e2c-82d9-f587d00540bd` | 3, 6, 7, 9, 12, 15–18, 24 | GET\|SET |
| 21 | `5a6d654c-7e35-4d4e-810d-069d15e0f79b` | 1, 2 | Read-only |
| 22 | `29144c1f-658d-4f47-a40f-0ed339428bf0` | 1 | 30-byte GET\|SET |

## Hazards

- Reading some controls hangs the camera's firmware until it is reset: GET_CUR on unit 6 selector 8 (512 bytes), any request to unit 8 selector 8, unit 10 selectors 22 and 23. `brio-xu` skips them (`KNOWN_HANGS` in `uvc/brio.rs`, plus `target/brio-xu/skip.json`).
- Recovery without unplugging: a USB port reset (`USBDeviceReEnumerate`), which `brio-xu reset` sends and `snapshot`/`list` send automatically.
- `bmControls` is incomplete (unit 2) and reading undeclared selectors is where most hangs were, so snapshots read values only for declared selectors.
- Two back-to-back baselines are identical: no control drifts on its own while idle.

## HDR

**HDR is the standard UVC backlight compensation control**: processing unit (unit 3), `PU_BACKLIGHT_COMPENSATION_CONTROL` (selector 1), 2 bytes little-endian. `1` = HDR on, `0` = HDR off.

- Found from four Options+ toggles (off → on → off → on → off): it was the only control that followed every toggle. Exposure time halving with HDR on (`CT_EXPOSURE_TIME_ABSOLUTE` 312 ↔ 156) is the effect, not the switch.
- Confirmed by writing it with `brio-xu set 3 1 0100` / `0000` with Options+ untouched: the picture changed. Options+'s UI didn't follow (it doesn't re-read the camera).
- No vendor command is needed: `openlogi-camera` already exposes backlight compensation, so forcing HDR off is a standard control write.
- Open question: the first HDR-on in a session also set byte 1 of unit 11 selector 9 (`010004007f1a` → `010104007f1a`) and byte 0 of unit 21 selector 1 (read-only); neither changed on later toggles. Not needed for HDR.

## Field of view

**FOV is unit 10 (`49e40215-f434-47fe-b158-0e885023e51b`) selector 5**, 1 byte: `0` = 90°, `1` = 78°, `2` = 65°.

- Found from Options+ 90 → 78 → 65 → 90: the only control that followed every change. Standard zoom (`CT_ZOOM_ABSOLUTE`) stayed at 100 throughout, so the presets are not zoom.
- Confirmed with `brio-xu set 10 5 01` with Options+ untouched: the picture changed to 78°, and the value held (the Options+ background agent didn't revert it).
- Before Options+ first ran in this session the camera was at `2` (65°): the setting is stored in the camera.
- Other changes seen once and not repeated: unit 22 selector 1 bytes 4–5 went `0x0228` → `0x025a` on the first 90 → 78 change only.
- Pan and tilt (`CT_PANTILT_ABSOLUTE`, ±72000 arc-seconds = ±20°) are digital: they only move the picture when zoomed in (zoom 100–400 = 1–4×). The camera reads back any value written, but moves its crop only in whole degrees: 0 to 2400 gave an identical picture and 3600 moved it, at 4× about 7% of the width per degree, so about 57 pan degrees span the picture at 1× (90°). Found in Phase 3b while adding drag-to-frame; dragging steps a degree at a time.
- At 3840 × 2160, 78° and 65° stutter: the camera crops its sensor for them and can't keep the frame rate. Every lower resolution, at 24, 30 and 60 fps, stays smooth at all three. Found in Phase 3b. MXBar noted it under the field-of-view control until 2 Jan 2027, when the owner found 4K at 30 fps and 65° smooth and had the note removed. What made the difference isn't known.

## What Options+ writes when it opens

Opening Options+ applied its saved settings: auto exposure mode, white balance temperature, pan/tilt reset, and vendor values including unit 21 selector 1 (`0500d002` = 1280×720, its preview format) and unit 10 selector 5 (FOV, 65° → 90°).

## Persistence across a KVM switch

Set HDR on and FOV 78° with `brio-xu`, switched the KVM to the other computer and back. HDR was still on; FOV was back at 90°, because the other computer runs Logi Options+, which applies its saved FOV when the camera connects there.

So the camera stores both settings itself, and any other host can change them. MXBar must re-apply the active profile's FOV and force HDR off (backlight compensation `0`) on every reconnect, not trust what the camera had.
