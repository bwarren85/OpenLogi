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
