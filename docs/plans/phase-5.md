# Phase 5 plan: packaging

Spec: `docs/superpowers/specs/2026-12-21-phase-5-packaging-design.md`. One commit per task, no upstream crate changes.

## Tasks

1. **Clear the Release warnings.** Fix the four Swift warnings in `CameraActivity.swift:55`, `CameraModel.swift:160`, `CameraPreview.swift:154` without changing behaviour. Check: a clean Release build shows no Swift warnings.
2. **Build the agent helper.** New `scripts/build-agent.sh` runs `cargo build -p openlogi-agent --release` for both Mac architectures and `lipo`s them into one `openlogi-agent`. A new Xcode target "MXBar Agent" (bundle ID `com.bwarren85.mxbar.agent`, `LSUIElement`, display name "MXBar Agent", executable `openlogi-agent`, Personal Team automatic signing, hardened runtime, no restricted entitlements) wraps it.
3. **Embed it in MXBar.** A Copy Files phase puts `MXBar Agent.app` in `Contents/Library/LoginItems` with "Code Sign On Copy". A new `app/MXBar/com.bwarren85.mxbar.agent.service.plist` (label `com.bwarren85.mxbar.agent.service`, `BundleProgram` = the helper's executable, `KeepAlive = { SuccessfulExit = false }`) goes to `Contents/Library/LaunchAgents`. Check: `codesign --verify --deep --strict` passes, and both bundles show team `523NAPDU5L` and the hardened runtime.
4. **Login items.** New `LoginItems.swift`:
   - registers the agent with `SMAppService.agent(plistName:)` on launch;
   - drives an "Open MXBar at login" switch in Settings (`SMAppService.mainApp`), on by default the first time;
   - shows a notice with an "Open Login Items" button when macOS needs approval.

   It does all this only when MXBar runs from `/Applications`; a Debug build never registers or unregisters anything.
5. **Menu bar first.** When launched at login, MXBar doesn't open its window. The Dock icon appears only while the main window is open (activation policy switches between regular and accessory).
6. **Icon.** The "Pair" icon (graphite rounded square, white pill, blue lens with a dark pupil) as the app icon in a new asset catalog. A one-colour template version of the pill and ring replaces the `computermouse` menu bar symbol. Check both at real sizes in a screenshot.
7. **Install script.** New `scripts/install.sh`:
   - builds Release, building a second time if the first fails on missing `uniffi_mxbar_bridge_*` symbols;
   - quits a running MXBar;
   - replaces `/Applications/MXBar.app` with `ditto`, then opens it;
   - waits until the agent answers on its socket.
8. **Switch over (you, with steps from me).** Quit the official OpenLogi and its agent, turn off its Login Items, move it to the Bin, and remove its "OpenLogi Agent" rows from Input Monitoring and Accessibility. Then the first `install.sh`, and grant MXBar Agent its two permissions once.
9. **Hardware checks.** Remaps, the thumb wheel, a custom shortcut, Back and Forward, and the camera page. Log out and back in: MXBar is in the menu bar and the buttons work. Run `install.sh` again: no permission prompts.
10. **Phase end.** Code-simplifier; bridge fmt, Clippy and tests; Debug and Release builds with no Swift warnings; the only upstream change is still the `members` line. Then record the results in `docs/plans/phase-5.md` and update `PLAN.md`.

## Review focus

- Reinstalling while the agent runs: the agent should restart on the new binary, not leave two running.
- Running MXBar from Xcode while the installed copy is registered: nothing is unregistered or duplicated.
- macOS asks to approve the login item: the notice appears and the switch shows the true state.
- The official OpenLogi still installed: `install.sh` stops and says to remove it first.
- Shortcuts without the virtual keyboard: they still type correctly, including modifier shortcuts.

## Results

Signed off on 22 Dec 2026. All hardware checks passed on the installed build on 22 Dec 2026, checked by the user:
- remaps, the thumb wheel, a custom shortcut, Back and Forward, and the camera page;
- log out and back in: MXBar returns with only its menu bar icon and no window, and the buttons work;
- `install.sh` run again: no permission prompts;
- the menu bar switch hides and restores the icon;
- the window adds and removes the Dock icon.

Checks at phase end: `cargo fmt --check`, `cargo clippy -D warnings` and `cargo test` (77 tests) on `mxbar-bridge`. Xcode Debug and Release builds succeed with no Swift warnings, and `codesign --verify --deep --strict` passes on both. The only warnings come from upstream's root `Cargo.toml` (an unused `description` field) and Xcode's App Intents metadata note. The only upstream change remains the workspace `members` line. Code-simplifier made three small changes, each committed on its own (07a28fe5, f68dc0b8, 5ba9a41c).

Found and fixed during the phase:
- The agent's own menu bar item showed. Upstream defaults `show_in_menu_bar` to on, so the bridge now turns it off on every connect (26c8ee5a).
- A reinstall could leave two agents running, or none (49ebcec8, 4a9e5d80).
- The login-item status was misread when the user switched MXBar off (db20d02e).
- The menu bar icon on macOS 27: see below.

macOS 27.3 doesn't let users add apps to Accessibility. MXBar Agent gets it through Privacy & Security > System & App Protection Override instead.

Left for later (minor, from the final review):
- the official-OpenLogi check in `install.sh` only looks at two paths;
- `AppDelegate` has a redundant `@MainActor`/`assumeIsolated`;
- `build-agent.sh` uses `--locked` but `build-bridge.sh` doesn't;
- ~~on a brand-new config, the agent can draw its own menu bar icon once before MXBar first connects~~ (fixed 22 Dec 2026: creating the bridge writes the setting before the agent is registered).

## Menu bar icon on macOS 27

Symptoms: MXBar's switch in System Settings > Menu Bar didn't hide its icon, so Thaw and Tuck, which hide apps by turning that switch off, couldn't hide it either. Separately, the icon was sometimes missing at launch with no menu bar tool running.

Cause: macOS, not MXBar's code. MenuBarAgent keeps one entry per app in `~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter.plist` (key `trackedApplications`). Each entry lists the processes whose icons its switch controls (`menuItemLocations`). MXBar's entry listed only `com.bwarren85.mxbar.agent`, because the agent drew its own icon before `show_in_menu_bar` was turned off (`config.toml` had it on until 00:22 on 22 Dec). After that:

- Turning the switch off changed nothing while MXBar ran: the switch controlled the agent's old icon, not MXBar's.
- macOS still checks the switch, by bundle ID, when MXBar starts. If Thaw or Tuck had left it off, the icon wasn't drawn. MenuBarAgent logs this as `Creating status item <id>, isAllowed: false`.

Restarting MenuBarAgent didn't rebuild the entry. What fixed it was removing MXBar's entry through cfprefsd (`defaults import`), then restarting MenuBarAgent and opening MXBar. The rebuilt entry lists `com.bwarren85.mxbar`, and the switch now hides the icon while MXBar runs. The stale entry of an old Courier Debug build (`com.brad.courier`) was removed in the same change. The file needs Full Disk Access to read, so the change ran from Terminal with temporary Full Disk Access.

To keep it fixed, MXBar Agent must never draw its own icon. The bridge turns `show_in_menu_bar` off when it's created, before MXBar registers the agent, and again on every connect. (Upstream's default is on.)

### Icon missing again, 22 Dec

A Debug build with the installed app's bundle ID was opened for testing at 10:20:14. MenuBarAgent logged `Started to track application .bundle(com.bwarren85.mxbar)`. At 10:20:20 the list changed as Tuck accessed it, with no click on Tuck logged, and the Debug build's icon went. Every launch of any copy after that logged `isAllowed: false`, including the installed app when `scripts/install.sh` restarted it, so the reinstall looked like the cause. The icon came back at 11:36:29, after the list had changed again and MXBar was reopened.

Test builds also shared the agent's ID, `com.bwarren85.mxbar.agent`. The agent restarts when its own file changes (upstream's `binary_watch`). After a Debug rebuild at 11:37 it restarted from `target/`, so the login service had most likely been running the test build's agent, not the installed one. It had also restarted at 10:20:10, 4 seconds before the fault above. From 11:53 Tuck could no longer hide MXBar's icon.

Debug builds now use `com.bwarren85.mxbar.debug` and `com.bwarren85.mxbar.debug.agent`, and `scripts/install.sh` deletes the Release build once it's installed. All other copies were deleted. Never keep a second copy with the installed app's IDs. To check which agent is running: `lsof -a -p $(pgrep -x openlogi-agent) -d txt | grep openlogi-agent`.

Not confirmed: that macOS's entry for MXBar pointed at a test copy. Reading it needs Full Disk Access.

At 11:59, with every test copy gone and MXBar reopened, Tuck still couldn't hide the icon: macOS removed four other icons and left MXBar's. The Mac was then due to be wiped, which should clear the entry. If the fault returns, `scripts/reset-menu-bar-entry.py` backs up the list, removes MXBar's entries and lets macOS rebuild them. It needs Full Disk Access for Terminal, and has only been tested on dummy lists, never the real one.

Not known: why Tuck switched MXBar off, and why opening Tuck didn't show it again. If it happens with no test copy involved, start there. To see macOS's decisions:

    /usr/bin/log show --last 1h --info --predicate 'process == "MenuBarAgent" AND eventMessage CONTAINS "isAllowed"'

Reference: github.com/boringbar/chest, `docs/APPROACH.md`.
