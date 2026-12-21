# Phase 5 design: packaging

Status: draft for the user's approval. Phase 5 of `PLAN.md` (auto-framing was dropped; packaging is the last phase).

## Intent

Turn MXBar into an app the user installs once and forgets. It lives in `/Applications`, starts at login in the menu bar, carries its own copy of the OpenLogi agent built from this fork, and keeps its macOS privacy permissions (Input Monitoring, Accessibility, Camera) across rebuilds and reinstalls. After it's installed the official OpenLogi app is removed. MXBar also gets its own icon.

## Goals

- `MXBar.app` embeds the unchanged `openlogi-agent`, built from this fork, as a nested helper app, and nothing else from upstream's GUI (no `openlogi-desktop`, no overlay, no Sparkle).
- MXBar opens at login (menu bar only) and the agent runs whenever the user is logged in, supervised by macOS.
- Rebuilding and reinstalling never asks for permissions again.
- One install step: a script that builds the Release app and replaces `/Applications/MXBar.app`.
- MXBar's own icon (Dock and menu bar).
- The Release build has no Swift warnings (fix the four in `CameraActivity.swift`, `CameraModel.swift`, `CameraPreview.swift`).

## Non-goals

- Developer ID signing, notarisation, a DMG, auto-update (Sparkle). Backlog only.
- Running on a Mac that isn't the user's.
- Any change to upstream crates. The only upstream edit stays the workspace `members` line.
- Bundling or launching `openlogi-overlay`.

## Anti-goals (a failure even if it technically works)

- macOS forgetting the Input Monitoring or Accessibility grant after a rebuild (the main thing this phase exists to prevent).
- Two agents running, or the official OpenLogi and MXBar both registering the same login service.
- Anything running hidden that the user can't see in System Settings → General → Login Items, or quit.
- The agent's own menu bar item showing (`show_in_menu_bar` stays `false`).
- The settings file being reset or migrated in a way that loses the user's mappings.

## Constraints and facts found

- **What the agent needs of its bundle** (checked in upstream code):
  - its executable must be named `openlogi-agent`: that's how it recognises itself (`openlogi-hid/src/transport.rs`) and finds a duplicate to take over (`openlogi-agent/src/takeover.rs`);
  - it decides dev vs production from its bundle ID (`Profile::detect`, `brand::is_dev_id`): any ID not ending in `-dev` is production, the socket the bridge already uses. No environment variable is needed;
  - nothing in the agent depends on its bundle ID being `org.openlogi.agent` or on the launchd label; `brand::AGENT_ID` and `AGENT_SERVICE_LABEL` are only used by upstream's GUI and packaging.
  - So the helper gets **its own identity** (as `PLAN.md` says). Reusing `org.openlogi.agent` would also likely fail to sign: that App ID belongs to OpenLogi's paid team (`8U3ZJ258K9`), and App IDs are unique across teams.
- **Registering the agent is the containing app's job** (upstream `openlogi-agent/src/autostart/macos.rs`): the GUI registers an embedded launchd plist with `SMAppService` (`KeepAlive = { SuccessfulExit = false }`, `BundleProgram` = the helper's executable). MXBar takes over that job.
- **Starting at login also needs `app_settings.launch_at_login = true`** in the agent's config: with it `false`, a login start goes dormant and exits after 60 s unless a GUI connects (`openlogi-agent/src/lifecycle.rs`, `gate`). The user's config already has `true` (default too). MXBar doesn't write it.
- **The official OpenLogi must still be removed before the first install.** Two agents would fight over the Bolt receiver (the second one takes the first over by executable name), and the official app's login item would keep starting its own. The settings file (`~/.config/openlogi/config.toml`) is shared and carries over untouched.
- **Signing:** Xcode's free Personal Team ("Apple Development" identity, team `523NAPDU5L`), automatic signing, hardened runtime, no app sandbox: the MXBar target already uses these. macOS keys the privacy grants to bundle ID + signing team, so as long as both stay the same, rebuilds keep them. The first launch of MXBar's agent will need the grants once, because its signature differs from the official app's.
- **One capability is lost:** the official agent carries the restricted `com.apple.developer.hid.virtual.device` entitlement (virtual HID keyboard), which needs a paid account's provisioning profile. Without it the agent falls back to posting keys as `CGEvent`s, which upstream supports (`openlogi-inject/.../virtual_keyboard.rs`). Sign the agent with no restricted entitlements. Re-test custom shortcuts and Browser Back/Forward.
- `MXBar` has no asset catalog yet; the Info.plist is generated (`GENERATE_INFOPLIST_FILE = YES`). Deployment target macOS 26. `ENABLE_USER_SCRIPT_SANDBOXING = NO` already.
- Xcode copies the bridge library out of the XCFramework before `scripts/build-bridge.sh` runs; the script now refreshes that copy, but a bridge API change still needs a second build (Release included).
- Project rules: nothing runs hidden; user-facing instructions are macOS UI steps; one commit per step.

## Approaches considered

1. **Xcode does the packaging (chosen by the user).** A target in the Xcode project builds `openlogi-agent` with cargo, wraps it as `OpenLogi Agent.app`, and MXBar embeds it and the launchd plist; Xcode signs everything with the Personal Team in one build. A small install script builds Release and copies it to `/Applications`. Keeps signing in Xcode's hands, which is what keeps the grants.
2. Upstream's `cargo xtask macos bundle` builds the helper, then copy it in. Rejected: it also builds the whole GPUI desktop app and ties every upstream sync to their tool's changes.
3. Build MXBar, then insert the agent and re-sign by hand with `codesign`. Rejected: fragile; one mistake and macOS forgets the grants.

## Decided

- **Packaging:** approach 1.
- **Helper:** `Contents/Library/LoginItems/MXBar Agent.app` (folder name = display name, as upstream does), bundle ID `com.bwarren85.mxbar.agent`, `CFBundleName`/`CFBundleDisplayName` "MXBar Agent", `LSUIElement = true`, executable `openlogi-agent` (required, see above) built `--release` from this fork for both Mac architectures (universal), signed by Xcode with the Personal Team (automatic signing), hardened runtime, no restricted entitlements. Version strings: MXBar's own. (Claude's call; follows `PLAN.md`'s "own bundle identity".)
- **Login service plist:** `Contents/Library/LaunchAgents/com.bwarren85.mxbar.agent.service.plist`, label `com.bwarren85.mxbar.agent.service`, otherwise the same as the official app's (`BundleProgram` pointing at the helper's executable, `KeepAlive = { SuccessfulExit = false }`).
- **Icon:** direction "C · Pair" from the brainstorm: a tall rounded pill (the mouse) beside a round lens (the camera), on a dark graphite rounded-square background, the lens in MXBar's accent blue (#0A84FF family) with a dark pupil. The menu bar version is a one-colour template image of the same two shapes (pill filled, lens as a ring), replacing the `computermouse` symbol. Mockup: `.superpowers/brainstorm/36494-1797853165/content/icon-directions.html` (local only).

## Proposed (Claude's calls, open to correction)

- **Login behaviour:** MXBar opens at login to the menu bar only, no window. Settings gets an "Open MXBar at login" switch, on by default (`SMAppService.mainApp`).
- **The agent is always registered while MXBar is installed** (`SMAppService.agent(plistName: "com.bwarren85.mxbar.agent.service.plist")`), independent of that switch, so remaps work from login even if MXBar itself doesn't open. MXBar registers it on launch if it isn't, and if macOS reports it needs approval, MXBar shows a notice with a button that opens Login Items settings.
- **Only the installed copy registers anything.** A Debug build run from Xcode (or any copy outside `/Applications`) never registers or unregisters login items; it talks to whatever agent is running, as today.
- **Dock icon:** shown only while the MXBar window is open (activation policy switches between regular and accessory); otherwise MXBar is menu bar only.
- **Install script** `scripts/install.sh` (run by Claude, or by the user from Terminal): builds Release (building twice when the bridge's API changed), quits a running MXBar, replaces `/Applications/MXBar.app`, and opens it. The agent restarts itself when its binary is replaced (upstream `binary_watch.rs`); the script confirms the new agent answers on the socket.
- **Removing the official OpenLogi** is a short list of macOS UI steps for the user (quit it and its agent, turn its entries off in Login Items, move it to the Bin, and remove its old "OpenLogi Agent" rows from Input Monitoring and Accessibility), done once, right before the first MXBar install.

## Left to the builder

- How the Xcode project produces the helper: a second target (with a build phase that runs cargo and places the binary) embedded by a Copy Files phase with "Code Sign On Copy", or another arrangement, as long as Xcode signs it with the Personal Team and hardened runtime.
- Asset catalog vs Icon Composer file for the app icon, and the exact drawing of the Pair icon, within the direction above.
- How the install script detects that a second build is needed.
- Fixes for the four Swift warnings.
- Where the login and approval UI sits within Settings.

## Done when

- MXBar and its agent start at login on the user's Mac, and the official OpenLogi is gone. The privacy panes list the agent as "MXBar Agent"; Login Items may list it under MXBar or the developer name instead, which macOS decides.
- Rebuilding and reinstalling with `scripts/install.sh` doesn't ask for any permission again.
- Remaps, the thumb wheel, custom shortcuts and Back/Forward still work through MXBar's agent; the camera page still works.
- The Release build has no Swift warnings; bridge fmt, Clippy and tests pass; the only upstream change remains the `members` line.
