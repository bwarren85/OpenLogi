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

## HDR and FOV

Not found yet: needs the Logi Options+ snapshot → change → snapshot → diff passes.

## HDR persistence across a KVM switch

Not tested yet.
