# Phase 7 plan: first-install reliability and review fixes

> **For agentic workers:** REQUIRED SUB-SKILL: use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new install of MXBar builds from a fresh clone, says plainly what it is waiting for (a permission, the agent, a login item), and the bugs found in the 22 Dec 2026 review are fixed.

**Architecture:** No new components. The bridge passes through two things it drops today (the agent's permission status and whether a mouse has an identity) and writes MXBar's button defaults when a mouse appears. The app shows that status, restarts a stopped agent through launchd, and gets a set of small, independent fixes. Logic that can be pure is pulled into small testable types.

**Tech stack:** Rust (`crates/mxbar-bridge`, UniFFI), Swift 6 / SwiftUI / AppKit (`app/MXBar`, macOS 26 target), POSIX sh (`scripts/`).

**Spec:** the review of 22 Dec 2026. It was not saved as a file, so each task below states the defect it fixes.

## Global constraints

- Read `CLAUDE.md` and `PLAN.md` first. This file wins over upstream's `AGENTS.md` for `app/`, `crates/mxbar-bridge/`, `docs/` and `scripts/`.
- **Don't modify upstream crates.** Everything here is in `crates/mxbar-bridge`, `app/`, `scripts/` and `docs/`. If a task seems to need an upstream change, stop and ask.
- The bridge connects with `connect_as(ClientKind::Gui)` and observes with `Observer`. Never call `declare_client`, `observe`, or compare `PROTOCOL_VERSION`.
- Config changes go through `openlogi-core` types and `reload_saved_config_with_verdict`. Swift never reads or writes the TOML.
- Never write `ShowActionsRing` as a default. The haptic panel default is Mission Control.
- UniFFI enums and errors: add new variants and fields at the end.
- One commit per task, conventional format (`fix(app): …`, `fix(bridge): …`, `build: …`). **No AI attribution in commits.**
- Nothing runs hidden: the mock agent runs in a visible Terminal window (`scripts/run-mock-agent.sh`), never in the background.
- Don't reset or remove macOS privacy grants (no `tccutil`). Permission states are checked by the user in System Settings.
- User-facing copy: plain sentences, sentence case, the names "MXBar" and "MXBar Agent".
- Use Context7 or Xcode's documentation search for current SwiftUI, AVFoundation and ServiceManagement APIs rather than memory.

### Checks used throughout

- Bridge: `cargo test -p mxbar-bridge <filter>`, then `cargo check -p mxbar-bridge`.
- App tests: `scripts/test-app.sh` (prints the "Test run with …" line on success).
- App build: `cd app && xcodebuild -project MXBar.xcodeproj -scheme MXBar -configuration Debug -derivedDataPath ../target/xcode build`. A change to the bridge's API needs this run twice (the first links the old headers).
- UI without hardware: `scripts/run-mock-agent.sh` in Terminal, then the "MXBar (mock agent)" scheme.
- `scripts/install.sh` replaces the installed app. Run it only where a task says so.

## Review focus

Conditions no single task's tests fully pin, most likely first. Each has a step in the task named.

1. The agent is running but outside launchd (the normal state after the first Input Monitoring grant) and then dies: MXBar starts it again within about 10 seconds and never starts a second copy (Task 6).
2. A permission is missing while the mock agent or an older agent is in use: no false permission notice appears (Task 4).
3. A mouse appears while its page was never opened: its defaults are written once, not on every snapshot, and existing bindings are never overwritten (Task 7).
4. A write fails and the follow-up read succeeds: the error stays until dismissed or the next successful write (Task 10).
5. Two preview starts overlap: the picker shows the mode the camera really has (Task 14).

---

## Group A: install scripts

### Task 1: make the scripts work on a fresh clone

Defects: `scripts/install.sh:28` writes its log to `target/` before that folder exists, so it exits before building. On a clone with no `app/Frameworks/MXBarBridge.xcframework` or `app/MXBar/Generated/`, Xcode fails while planning the build, and the retry at `install.sh:35` only catches a different error. `build-bridge.sh:25` and `build-agent.sh:24` build two architectures but never check the Rust targets or cargo exist.

**Files:**
- Create: `scripts/check-toolchain.sh`
- Modify: `scripts/install.sh`, `scripts/test-app.sh`, `scripts/build-bridge.sh`, `scripts/build-agent.sh`

- [x] **Step 1: write `scripts/check-toolchain.sh`.** POSIX sh, `set -eu`, adds `$HOME/.cargo/bin` to `PATH`. It exits 0 silently when `cargo` and `rustup` are found and `rustup target list --installed` lists both `aarch64-apple-darwin` and `x86_64-apple-darwin`. Otherwise it prints one of these and exits 1:
  - `Rust isn't installed. Install it from https://rustup.rs, then run this again.`
  - `Rust is missing a build target. In Terminal, run: rustup target add <missing targets>` (name only the missing ones).
- [x] **Step 2: call it** as the first command after `cd "$ROOT"` in `build-bridge.sh` and `build-agent.sh`: `"$ROOT/scripts/check-toolchain.sh"`.
- [x] **Step 3: in `install.sh`,** add `mkdir -p "$ROOT/target"` before the `echo "Building MXBar…"` line. Before the first `build`, run the toolchain check, then run `scripts/build-bridge.sh` (output appended to `$LOG`) when either `app/Frameworks/MXBarBridge.xcframework` or `app/MXBar/Generated/mxbar_bridge.swift` is missing. On failure print the last 20 log lines and exit 1.
- [x] **Step 4: the same bridge pre-build in `test-app.sh`,** before its first `run`.
- [x] **Step 5: change `install.sh`'s success message** to two lines: `MXBar is installed and its agent is running.` and `If a mouse doesn't appear, MXBar's window says which permission MXBar Agent still needs.`
- [x] **Step 6: verify.**
  - `sh -n` on all five scripts.
  - With `PATH=/usr/bin:/bin HOME=/nonexistent scripts/check-toolchain.sh`: prints the "Rust isn't installed" line, exits 1.
  - `scripts/test-app.sh` from this checkout's current state (no `target/`, no `app/Frameworks`, no `app/MXBar/Generated`): ends with the "Test run with" line. If it fails, the fresh-clone build is still broken; fix that before going on.
- [x] **Step 7: commit** `build: make the install and test scripts work on a fresh clone`.

---

## Group B: first-run reliability

### Task 2: the bridge reports whether a mouse has an identity

Defect: Swift can't tell when a listed mouse gains the identity its buttons are saved under, so nothing can retry a read that failed with `NoIdentity` (Tasks 7 and 8 need this).

**Files:**
- Modify: `crates/mxbar-bridge/src/devices.rs`, its tests
- Modify: every Swift site that builds a `Mouse` by hand (tests and previews; find with `grep -rn "Mouse(" app/`)

**Interfaces:**
- Produces: `Mouse.has_identity: bool` (Swift: `hasIdentity`), the last field of the record. True when `pointer::target(inventory, mouse, config)` would return a `key`. Derive it from the same inventory field that function reads; don't duplicate its rule, call or share it.

- [x] **Step 1: failing test** in the `devices.rs` test module: `a_mouse_without_a_key_has_no_identity` (build the inventory the existing tests use, without the identity, assert `!mouse.has_identity`) and `a_mouse_with_a_key_has_an_identity`.
- [x] **Step 2:** `cargo test -p mxbar-bridge identity` fails to compile (no such field).
- [x] **Step 3: add the field** and fill it in `devices::mice`. Because `Mice` is compared before `on_mice` is sent, an identity arriving now triggers an update.
- [x] **Step 4:** tests pass; build the app twice; fix Swift call sites.
- [x] **Step 5: commit** `feat(bridge): report whether a mouse has an identity yet`.

### Task 3: the bridge reports the agent's permissions

Defect: `report_mice` (`crates/mxbar-bridge/src/lib.rs:230`) reads only `snapshot.inventory`. The agent's `snapshot.status` says whether it holds Input Monitoring and Accessibility; MXBar drops it and blames the hardware.

**Files:**
- Create: `crates/mxbar-bridge/src/health.rs`
- Modify: `crates/mxbar-bridge/src/lib.rs`

**Interfaces:**
- Produces (Rust, exported through UniFFI):

  ```rust
  /// What MXBar Agent is allowed to do, from its latest snapshot.
  #[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
  pub struct AgentPermissions {
      /// It can open the mice (Input Monitoring).
      pub input_monitoring: bool,
      /// It can remap buttons (Accessibility).
      pub accessibility: bool,
      /// It has Input Monitoring but couldn't open a device: another app
      /// (Logi Options+) holds it, or macOS needs a logout.
      pub device_blocked: bool,
  }
  pub(crate) fn permissions(input_monitoring: bool, accessibility: bool, open_failures: bool) -> AgentPermissions
  ```
- Produces: `BridgeListener::on_permissions(&self, permissions: AgentPermissions)`, added as the trait's last method. Sent on the first snapshot of each connection and whenever the value changes.
- Produces: `Bridge::request_accessibility_prompt(&self)`: when connected, spawns `client.request_accessibility_prompt(context::current())` on the runtime and ignores the result; does nothing when disconnected.

- [x] **Step 1: failing tests** in `health.rs`: `a_blocked_device_needs_the_grant_first` asserts `permissions(false, true, true).device_blocked == false` and `permissions(true, true, true).device_blocked == true`; `grants_pass_through` asserts the two booleans are copied.
- [x] **Step 2:** `cargo test -p mxbar-bridge health` fails.
- [x] **Step 3: implement** `health.rs`. In `report_mice`, build it from `observation.snapshot.status` (`input_monitoring_granted`, `accessibility_granted`, `hid_open_failures`) and send `on_permissions` on change, the same way `last` gates `on_mice`.
- [x] **Step 4:** tests pass, `cargo check -p mxbar-bridge`.
- [x] **Step 5: commit** `feat(bridge): report the agent's permissions`.

### Task 4: MXBar shows a missing permission

Defect: with Input Monitoring missing, the app shows "Connected" and "Not found. Check the Bolt receiver." With only Accessibility missing, the mouse looks fine and no remap works.

**Files:**
- Create: `app/MXBar/PermissionNotice.swift`
- Modify: `app/MXBar/AgentModel.swift`, `app/MXBar/MainWindow.swift` (`HomeView`, `status(of:)`), `app/MXBar/MenuBarContent.swift`
- Test: `app/MXBarTests/PermissionNoticeTests.swift`

**Interfaces:**
- Consumes: `AgentPermissions`, `BridgeListener.onPermissions`, `Bridge.requestAccessibilityPrompt()` (Task 3).
- Produces:

  ```swift
  /// What to tell the user about a permission MXBar Agent lacks.
  struct PermissionNotice: Equatable {
      enum Kind { case inputMonitoring, accessibility, deviceBlocked }
      let kind: Kind
      let title: String
      let message: String
      /// The Privacy & Security pane to open; nil for `.deviceBlocked`.
      let settingsURL: URL?
  }
  extension AgentPermissions {
      /// The most important thing missing, or nil when nothing is.
      var notice: PermissionNotice? { get }
  }
  ```
- Produces: `AgentModel.permissions: AgentPermissions?` (`private(set)`, set by `onPermissions`, reset to `nil` whenever the connection isn't `.connected`), and `AgentModel.askForAccessibility()` which calls the bridge.

Exact copy and order (first match wins):

| Condition | Title | Message | URL |
|---|---|---|---|
| `!inputMonitoring` | MXBar Agent needs Input Monitoring | Without it MXBar can't see your mice. Turn on MXBar Agent in Privacy & Security > Input Monitoring. | `x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent` |
| `deviceBlocked` | Another app is holding your mouse | Quit Logi Options+ if it's running. If that doesn't help, log out and back in. | none |
| `!accessibility` | MXBar Agent needs Accessibility | Without it your buttons keep their default actions. Allow MXBar Agent in Privacy & Security > Accessibility. On macOS 27 it's under System & App Protection Override. | `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility` |

- [x] **Step 1: failing tests** `PermissionNoticeTests`: nothing missing gives `nil`; Input Monitoring missing wins over Accessibility missing; `deviceBlocked` gives `.deviceBlocked` with a nil URL; Accessibility alone gives `.accessibility` and the title above.
- [x] **Step 2:** `scripts/test-app.sh` fails.
- [x] **Step 3: implement** the type and `AgentModel` changes.
- [x] **Step 4: show it.** A private `PermissionNoticeView` (title, message, an "Open Privacy & Security" button when there is a URL, and an "Ask Again" button for `.accessibility` calling `askForAccessibility()`), styled like `ApprovalNotice` in `MenuBarContent.swift`. Place it in `MenuBarContent` after `AgentNotice`, and in `HomeView` under the connection `NoticeCard`. In `AgentModel.status(of:)`, when a mouse is absent and `permissions?.inputMonitoring == false`, return `"Waiting for Input Monitoring"` instead of the "Not found…" lines.
- [x] **Step 5: verify.** Tests pass. With the mock agent running: no permission notice appears (Review focus 2). If the mock reports a permission as missing, do not special-case it in MXBar; report it.
- [x] **Step 6: commit** `feat(app): say which permission MXBar Agent is missing`.

### Task 5: keep a failed agent registration visible

Defect: in `LoginItems.setUp()` a failed `agent.register()` stores `problem`, then the successful `mainApp.register()` clears it (`LoginItems.swift:99`). The error is only ever shown in the Settings footer.

**Files:**
- Modify: `app/MXBar/LoginItems.swift`, `app/MXBar/SettingsView.swift`, `app/MXBar/MenuBarContent.swift`, `app/MXBar/MainWindow.swift`

**Interfaces:**
- Produces: `LoginItems.agentProblem: String?` (`private(set)`), set only by the agent's registration and cleared only when that succeeds or `agentStatus == .enabled` on `refresh()`. `problem` keeps covering the "Open MXBar at login" switch.

- [x] **Step 1:** change `attempt` to return the error text (`String?`, nil on success) and have each caller assign its own property.
- [x] **Step 2: show `agentProblem`** in the Settings footer ahead of `problem`, and as a notice in the menu bar panel and `HomeView`: title `MXBar Agent couldn't be set up`, message the error text, button "Open Login Items". `HomeView` needs `LoginItems` in its environment: add `.environment(loginItems)` to the main window in `MXBarApp.swift`.
- [x] **Step 3: verify** the app builds and the tests pass. There is no automated test, and a registration failure can't be forced safely on the installed app, so this one is checked by reading the code.
- [x] **Step 4: commit** `fix(app): keep a failed agent registration visible`.

### Task 6: restart a stopped agent

Defect: after the first Input Monitoring grant the agent exits cleanly and relaunches itself outside launchd, which doesn't restart a clean exit (`KeepAlive = { SuccessfulExit = false }`). If that copy later dies, nothing starts it; MXBar says to log out and back in.

**Files:**
- Create: `app/MXBar/AgentRestart.swift`
- Modify: `app/MXBar/AgentModel.swift`, `app/MXBar/MXBarApp.swift`, `app/MXBar/Formatting.swift`, `app/MXBar/LoginItems.swift`
- Test: `app/MXBarTests/AgentRestartTests.swift`

**Interfaces:**
- Produces:

  ```swift
  /// Decides when to ask launchd to start MXBar Agent again.
  struct AgentRestartPolicy {
      /// How long the agent must have been unreachable.
      static let patience: TimeInterval = 5
      /// The shortest time between two attempts.
      static let spacing: TimeInterval = 30
      /// Feed every connection state with the time it arrived. Returns
      /// true when a restart should be attempted now.
      mutating func shouldRestart(state: ConnectionState, registered: Bool, now: Date) -> Bool
  }
  ```
  Rule: true only when `registered`, the state has been `.agentNotRunning` continuously for at least `patience`, and no attempt was made in the last `spacing`. Any other state resets the "unreachable since" time. Changed while building: `.connecting` is ignored, because the bridge sends it before every retry.
- Produces: `LoginItems.agentIsRegistered: Bool` (`isInstalled && agentStatus == .enabled`) and `LoginItems.agentLabel` (the plist name without `.plist`, replacing the hand-written label if one is added).
- Produces: `AgentModel.onConnectionState: ((ConnectionState) -> Void)?`, called from `apply(_ state:)`.

- [x] **Step 1: failing tests:** `waits_before_restarting` (false at 0 s and 4 s, true at 5 s); `does_not_restart_an_unregistered_agent`; `spaces_attempts` (true at 5 s, false at 20 s, true at 35 s, with the state `.agentNotRunning` throughout); `a_connection_resets_the_wait` (`.connected` at 3 s, `.agentNotRunning` at 4 s, false at 8 s, true at 9 s).
- [x] **Step 2:** `scripts/test-app.sh` fails.
- [x] **Step 3: implement the policy,** and a `@MainActor final class AgentRestart` that owns a policy, takes `LoginItems`, and on a true answer runs `/bin/launchctl kickstart gui/<getuid()>/<agentLabel>` with `Process` on a background queue. No `-k` flag: a running job must never be killed. The bridge only re-reports the state every 10 s at most, so `AgentRestart` also re-asks the policy once, `patience` seconds after the first `.agentNotRunning`.
- [x] **Step 4: wire it** in `MXBarApp.init` after `loginItems.setUp()`: `model.onConnectionState = { restart.connectionChanged($0) }`. Keep the `AgentRestart` alive in a `@State`.
- [x] **Step 5: copy.** In `Formatting.swift` change `.agentNotRunning`'s recovery to `MXBar starts it again within a few seconds. If this stays, open Settings to check Login Items.`
- [x] **Step 6: verify.** Tests pass and the app builds. Read `launchctl print gui/$(id -u)/com.bwarren85.mxbar.agent.service` to confirm the label matches `agentLabel`. The live check (kill the agent, watch it return) is the user's, in Task 22.
- [x] **Step 7: commit** `fix(app): start MXBar Agent again when it stops`.

### Task 7: write MXBar's button defaults when a mouse appears

Defect: the defaults are written only inside `bindings_panel` (`crates/mxbar-bridge/src/bindings/service.rs:70`), which runs when a mouse's page opens. Until then the haptic panel resolves to upstream's Actions Ring, which MXBar doesn't bundle, so a press does nothing.

**Files:**
- Modify: `crates/mxbar-bridge/src/bindings.rs`, `crates/mxbar-bridge/src/bindings/tests.rs`, `crates/mxbar-bridge/src/lib.rs`

**Interfaces:**
- Consumes: the existing `missing_defaults` and `write_defaults` in `bindings.rs`, and `pointer::target`.
- Produces:

  ```rust
  /// Write MXBar's defaults for every control of `targets` that has none
  /// stored. Returns whether anything changed.
  pub(crate) fn fill_missing_defaults(config: &mut Config, targets: &[(MouseId, String)]) -> bool
  ```
  `targets` pairs each present mouse with its config key.

- [x] **Step 1: failing tests** in `bindings/tests.rs`: `a_new_mouse_gets_mxbars_defaults` (a default `Config`, the MX Master 4 with a key: returns true, and the haptic panel's stored action is Mission Control, not `ShowActionsRing`); `defaults_are_written_once` (a second call returns false); `stored_bindings_are_kept` (set one control first, call, assert it's unchanged).
- [x] **Step 2:** `cargo test -p mxbar-bridge defaults` fails.
- [x] **Step 3: implement** `fill_missing_defaults` from the two existing helpers.
- [x] **Step 4: call it from `report_mice`.** Pass `observe_agent` and `report_mice` the whole `config::Saver` instead of only its `link`. Keep the last set of `(MouseId, key)` pairs in a local; when it changes, run on `tokio::task::spawn_blocking`: read the config, and only if something is missing, `saver.edit(|config| { fill_missing_defaults(config, &targets); })`. Use `edit`, never `edit_and_wait`, here: `edit_and_wait` blocks on the runtime this code is already on. Errors are ignored, as with the menu bar setting; `bindings_panel` still fills defaults as a fallback.
- [x] **Step 5:** tests pass; `cargo clippy -p mxbar-bridge --all-targets -- -D warnings`.
- [x] **Step 6: commit** `fix(bridge): write a mouse's default buttons when it appears`.

### Task 8: retry the button map's first read

Defect: `buttons.refresh()` runs only in `MousePanelView.onAppear` (`MousePanelView.swift:41`). If the first read fails (`NoIdentity`, or the agent not yet connected), the page shows a banner and no map until the user leaves and returns.

**Files:**
- Modify: `app/MXBar/ButtonsModel.swift`, `app/MXBar/AgentModel.swift`, `app/MXBar/MousePanelView.swift`

**Interfaces:**
- Consumes: `Mouse.hasIdentity` (Task 2).
- Produces: `ButtonsModel.seen(_ mouse: Mouse?)`. It re-reads only when a read was asked for before (a private `wanted` flag set by `refresh()`), `panel == nil`, nothing is in flight, and `mouse?.hasIdentity == true`. A `nil` mouse clears `panel`.

- [x] **Step 1: implement `seen`** and call `buttons[.master]?.seen(mice.master)` and the same for `.anywhere` in `AgentModel.apply(_ mice:)`, beside the `pointers[…].seen` calls.
- [x] **Step 2: empty state.** In `MousePanelView.stage`, when `buttons.panel == nil && !buttons.isWorking`, show a "Try Again" button that calls `buttons.refresh()`.
- [x] **Step 3: verify** with the mock agent: open the MX Master page, type `disconnect` in the mock's console and reconnect; the map returns without leaving the page.
- [x] **Step 4: commit** `fix(app): read the button map again once the mouse can answer`.

### Task 9: retry device pictures that failed to load

Defect: `DeviceImages.loadAll()` runs once at launch (`DeviceImages.swift:38`). A first launch offline leaves SF Symbols until relaunch. A failed in-colour load is also never retried, because `inTheirColour` keeps the id.

**Files:**
- Modify: `app/MXBar/DeviceImages.swift`, `app/MXBar/AgentModel.swift`, `app/MXBar/MainWindow.swift`

- [x] **Step 1:** add `func retryMissing()`: loads each `DeviceID.shown` id that has no image and isn't in flight. On a failed load that came from `seen`, also remove the id from `inTheirColour`.
- [x] **Step 2: call `retryMissing()`** from `AgentModel.apply(_ state:)` when the state becomes `.connected`, and from `HomeView.onAppear`.
- [x] **Step 3: verify** the app builds and the pictures still load with the mock agent.
- [x] **Step 4: commit** `fix(app): retry device pictures that failed to load`.

---

### Task 23: don't save defaults under a receiver slot

Added 22 Dec 2026, found while reviewing Task 7. Defect: `bindings_panel` (`crates/mxbar-bridge/src/bindings/service.rs`) still writes MXBar's defaults when the page of a sleeping or unidentified mouse opens. Its key is then the receiver slot's, and that entry later out-ranks the mouse's own.

**Files:**
- Modify: `crates/mxbar-bridge/src/bindings/service.rs`, `crates/mxbar-bridge/src/lib.rs` (and `bindings.rs` or `pointer.rs` if the shared rule moves there), tests

**Interfaces:**
- One owner for "may MXBar save defaults for this mouse": awake (`online`) and `identified`, used by both `bindings_panel` and Task 7's `defaultable_mice`.
- A mouse that fails the rule: nothing is saved, and the returned panel still shows MXBar's defaults (never Actions Ring) for controls with nothing stored.

- [x] **Step 1: failing tests** for the rule's use by the panel path: an asleep or unidentified mouse gets no saved defaults, and its panel still shows Mission Control on the haptic panel; an awake, identified mouse is saved as before.
- [x] **Step 2:** the tests fail.
- [x] **Step 3: implement.**
- [x] **Step 4:** `cargo test -p mxbar-bridge`, `cargo clippy -p mxbar-bridge --all-targets -- -D warnings`.
- [x] **Step 5: commit** `fix(bridge): don't save default buttons under a receiver slot`.

---

## Group C: everyday bugs

### Task 10: keep a failed change's error on screen

Defect: a failed write sets `problem`, then the automatic re-read succeeds and sets `problem = nil` (`PointerModel.swift:119-132`, `ButtonsModel.swift:147-160`). The banner flashes and vanishes.

**Files:**
- Create: `app/MXBar/ProblemState.swift`
- Modify: `app/MXBar/PointerModel.swift`, `app/MXBar/ButtonsModel.swift`
- Test: `app/MXBarTests/ProblemStateTests.swift`

**Interfaces:**
- Produces:

  ```swift
  /// A model's last failure. A failed change stays until the next change
  /// succeeds or the user dismisses it; a failed read clears on any success.
  struct ProblemState: Equatable {
      private(set) var message: String?
      mutating func failed(_ message: String, isWrite: Bool)
      mutating func succeeded(isWrite: Bool)
      mutating func dismiss()
  }
  ```

- [x] **Step 1: failing tests:** `a_read_does_not_clear_a_failed_change` (`failed("x", isWrite: true)`, `succeeded(isWrite: false)`, message is `"x"`); `a_change_clears_it`; `a_read_clears_a_failed_read`; `dismiss_clears_it`; `a_failed_read_replaces_nothing_newer` (a write failure followed by a read failure keeps the write's message).
- [x] **Step 2:** `scripts/test-app.sh` fails.
- [x] **Step 3: implement,** and use it in both models: `problem` becomes a computed `String?` over a stored `ProblemState`. In `PointerModel.applyScroll` (`:142`) the success path calls `succeeded(isWrite: false)`.
- [x] **Step 4:** tests pass.
- [x] **Step 5: commit** `fix(app): keep a failed change's error until it's dismissed`.

### Task 11: record shortcuts that use Shift with a digit or symbol

Defect: `ButtonMap.swift:566` builds the key from `event.charactersIgnoringModifiers`, which still applies Shift. ⌘⇧4 becomes `Cmd+Shift+$`, which the agent's parser rejects, so the recorder refuses it.

**Files:**
- Modify: `app/MXBar/ButtonMap.swift` (the shortcut recorder near lines 540-580)
- Test: `app/MXBarTests/ShortcutKeysTests.swift`

**Interfaces:**
- Produces, on the recorder type and no longer `private`:

  ```swift
  /// "Cmd+Shift+4" from a key code, the character the key types with no
  /// modifiers held, and the held modifiers; nil for a key with no name.
  static func keys(keyCode: UInt16, unmodified: String?, flags: NSEvent.ModifierFlags) -> String?
  ```
  The event-taking wrappers pass `event.characters(byApplyingModifiers: [])` as `unmodified`.

- [x] **Step 1: failing tests:** `shift_with_a_digit_keeps_the_digit` (`keys(keyCode: 21, unmodified: "4", flags: [.command, .shift]) == "Cmd+Shift+4"`); `named_keys_win` (`keyCode: 36` gives a string ending in `Return` whatever `unmodified` is); `a_key_with_no_character_is_refused` (`unmodified: nil`, an unnamed key code, gives `nil`). Take the modifier spellings from the existing `modifiers` table.
- [x] **Step 2:** fails.
- [x] **Step 3: implement.** The label shown while recording (`held`) uses the same unmodified character.
- [x] **Step 4:** tests pass.
- [x] **Step 5: commit** `fix(app): record shortcuts that use Shift with a digit or symbol`.

### Task 12: stop the per-app speed slider showing another app's value

Defect: `SliderRow.held` is cleared only in `.onChange(of: isWorking)` (`DesignKit.swift:497`). `AppScrollCard` passes a constant `isWorking: false` (`MousePanelView.swift:323`), so after one drag the slider shows that value for every app, and a click then saves it to the wrong app.

**Files:**
- Modify: `app/MXBar/DesignKit.swift`, `app/MXBar/MousePanelView.swift`

- [x] **Step 1:** in `SliderRow`, add `.onChange(of: value) { if !editing { held = nil } }` beside the existing `onChange`.
- [x] **Step 2:** where `AppScrollCard(app:model:)` is created in `MousePanelView.settings`, add `.id(app)`.
- [ ] **Step 3: verify** with the mock agent: give two apps a custom speed, drag one, switch the profile picker to the other; the slider shows the second app's own value. Also drag a camera or pointer slider and confirm it doesn't jump back mid-drag.
- [x] **Step 4: commit** `fix(app): show each app's own scroll speed after a drag`.

### Task 13: refuse a camera profile rename onto an existing name

Defect: `rename_profile` (`crates/mxbar-bridge/src/camera/service.rs:183`) checks only that `from` exists, then saves under `to`, silently replacing a profile already called `to`.

**Files:**
- Modify: `crates/mxbar-bridge/src/camera/service.rs` (and its tests, or `camera.rs`'s test module if that is where service tests live)

**Interfaces:**
- Produces: `CameraError::NameTaken { name: String }`, the enum's last variant, message `There's already a profile called “{name}”.`
- Produces: a pure helper `fn rename_refusal(existing: impl Iterator<Item = impl AsRef<str>>, from: &str, to: &str) -> Option<CameraError>`: `UnknownProfile` when `from` isn't there, `NameTaken` when `to != from` and `to` is there, otherwise `None`.

- [x] **Step 1: failing tests:** `renaming_onto_another_profile_is_refused`, `renaming_to_the_same_name_is_allowed`, `renaming_a_missing_profile_is_refused`.
- [x] **Step 2:** `cargo test -p mxbar-bridge renam` fails.
- [x] **Step 3: implement** and call it in `rename_profile` in place of the `contains_key` check. Check how `CameraModel` turns `CameraError` into text (`describe`) and add the new case if it switches over cases.
- [x] **Step 4:** tests pass; build the app twice.
- [x] **Step 5: commit** `fix(bridge): refuse renaming a camera profile onto an existing one`.

### Task 14: tie each preview result to the start that produced it

Defects, all in `app/MXBar/CameraPreview.swift`:
- `started(_:)` (`:177`) accepts any outcome while `status == .starting`. With two starts queued, the first's result is taken as the second's and the real one is dropped, so the picker shows the wrong mode.
- `run` (`:187`) never checks `session.isRunning` after `startRunning()`, so a failed start shows as running with a black picture.
- The Camera permission is read only in `start()`, so allowing it in System Settings isn't noticed until the page is reopened.

**Files:**
- Modify: `app/MXBar/CameraPreview.swift`

- [x] **Step 1: generation.** Add `@ObservationIgnored private var generation = 0`. Increment it in `start()` (after the permission and `uniqueID` guards pass) and in `stop(then:)`. Capture it in `start()`, pass it into `Outcome` (new field `generation: Int`), and make `started` begin with `guard outcome.generation == generation, viewers > 0 else { return }`, replacing the `status == .starting` test.
- [x] **Step 2: failed start.** In `run`, after `session.startRunning()`: if `!session.isRunning`, unlock the device if it was locked and return `Outcome(failure: .failed("The camera didn't start. Another app may be using it."))`.
- [x] **Step 3: permission.** Observe `NSApplication.didBecomeActiveNotification` in `init`; when `viewers > 0` and `status` is `.denied` or `.needsAccess`, call `start()`.
- [x] **Step 4: verify** with a Brio connected (the user, in Task 22, if none is available): open the camera page, pick a resolution and then a frame rate quickly several times; the picker always matches the picture. The app builds with no new Swift warnings.
- [x] **Step 5: commit** `fix(app): match each preview result to the start that produced it`.

### Task 15: don't restart the camera when a device page opens

Defect: `CameraPanelView.swift:15-44` starts with `width = 0`, renders the narrow branch, then flips to the wide branch on first layout. The two branches are different view identities, so the preview disappears and reappears, stopping and starting the capture session. `MousePanelView.swift:17-40` has the same flip; there it resets popover and slider state.

**Files:**
- Modify: `app/MXBar/CameraPanelView.swift`, `app/MXBar/MousePanelView.swift`

- [x] **Step 1: camera page, one identity.** Replace the `if`/`else` with one container: `let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 16)) : AnyLayout(VStackLayout(spacing: 0))`, containing in order: `stage(maxPreviewHeight: wide ? nil : 280)` with its padding chosen by `wide`, a `Divider()` shown only when narrow, and the one `ScrollView` with the controls (its width frame and padding chosen by `wide`). The stage and the scroll view must each appear once in the body, outside any `if`.
- [x] **Step 2: both pages, no first-frame flip.** While `width == 0`, render `Color.clear` instead of either layout, so the first real layout is the right one. Keep `onGeometryChange` on the outer `Group`.
- [x] **Step 3: verify.** Open the Brio page in the default window: the camera light comes on once and stays on. Resize the window across 820 pt: the picture keeps playing. Resizing the mouse page across 900 pt may still close an open popover; that is accepted.
- [x] **Step 4: commit** `fix(app): keep the camera running when the page lays out`.

---

## Group D: check first, then fix

Each of these was found by reading the code, not by seeing it happen. Start by trying to reproduce it. If it doesn't reproduce, change nothing, and record "not reproduced" with what was tried under Results at the end of this file. Tasks 16 and 17 need real hardware or the mock agent's write delay; if neither shows it, leave them for the user's check in Task 22.

### Task 16: slider changes made from the keyboard

Suspected: `SliderRow` commits only from `onEditingChanged(false)` (`DesignKit.swift:477-491`), which the arrow keys and VoiceOver may never trigger.

- [ ] **Step 1: reproduce.** Turn on Keyboard navigation in System Settings > Keyboard, Tab to "Tracking speed", press the right arrow, wait, reopen the page. Reproduced if the value didn't stick.
- [ ] **Step 2: fix if reproduced.** In the slider binding's setter, when `!editing`, start a `Task` held in `@State` that sleeps 400 ms and then calls `commit(held)`; cancel the previous task on each new value and when editing begins.
- [ ] **Step 3: commit** `fix(app): save slider changes made from the keyboard`.

### Task 17: switches that bounce while a change is saved

Suspected: `SwitchRow` (`DesignKit.swift:231`) shows the model's value, which only changes when the bridge replies, so a switch may flip back and forward again on a slow (Bluetooth) write.

- [ ] **Step 1: reproduce** on the MX Anywhere 3S over Bluetooth: flip "Smooth scrolling" and watch for on, off, on.
- [ ] **Step 2: fix if reproduced.** Give `SwitchRow` a `@State private var held: Bool?` set in the setter, shown in place of `isOn` while non-nil, and cleared when `isWorking` becomes false or `isOn` changes. Apply the same to a segmented picker only if it was seen bouncing too.
- [ ] **Step 3: commit** `fix(app): hold a switch steady while its change is saved`.

### Task 18: "In use by another app" flashing for MXBar's own preview

Suspected: `brioLiveLabel` (`AgentModel.swift:137`) says "Live" only when `preview.status == .running`; while MXBar's own preview is starting or stopping, the camera is streaming and the label reads "In use by another app".

- [x] **Step 1: reproduce:** open and close the floating preview with the menu bar panel or home page visible.
- [ ] **Step 2: fix if reproduced.** Add `private(set) var isStopping = false` to `CameraPreview`: set in `stop(then:)`, cleared by a main-queue hop at the end of the session-queue closure. In `brioLiveLabel`, when status is `.starting` or `isStopping`, return `"Live"`.
- [ ] **Step 3: commit** `fix(app): don't call MXBar's own preview another app`.

### Task 19: ⌘1 and ⌘2 disabled after launch

Suspected: `.disabled(!model.hasPage(id))` inside `.commands` (`MXBarApp.swift:34-44`) may not be re-evaluated when the model changes.

- [x] **Step 1: reproduce** with the mock agent: launch, wait for the mice, open the View menu; the device items should be enabled.
- [ ] **Step 2: fix if reproduced.** Move the buttons into `private struct DeviceCommands: View` taking the model, and use it inside the `CommandGroup`.
- [ ] **Step 3: commit** `fix(app): enable the device menu items once devices appear`.

### Task 20: the window at login

Suspected: `AppDelegate` closes the main window with one main-queue hop (`AppLaunch.swift:11-19`). If SwiftUI hasn't made the window yet it stays open; if it has, the Dock icon may flash.

- [ ] **Step 1: reproduce** (the user, at their next login): does a window or a Dock icon flash appear?
- [ ] **Step 2: fix if reproduced.** Retry the close every 50 ms, up to 20 times, stopping at the first window found.
- [ ] **Step 3: commit** `fix(app): keep the window closed when MXBar opens at login`.

---

## Group E: accessibility and smaller fixes

### Task 21: accessibility and small fixes

Seven small changes, each its own commit, in this order.

**a. Pan, tilt and reset without a mouse.** `FramingCard` (`CameraPanelView.swift:501`) has only field of view and zoom; pan and tilt exist only as a drag on the preview and reset only as a double-click (`:233-255`).
- [x] Move the reset from `FramingGestures.reset` into `CameraModel.resetFraming()` and call that from the gesture.
- [x] In `FramingCard`, add `ControlRow(panel: panel, control: .pan)` and `.tilt` (disabled while the picture isn't zoomed in, as the gesture is) and a "Reset Framing" button.
- [x] Change the preview's accessibility hint to `Drag to move the picture, pinch to zoom, double-click to reset. The Framing controls do the same.`
- [x] Commit `feat(app): frame the camera without a mouse`.

**b. Floating preview controls for VoiceOver.** Mirror and Grid exist only while hovering (`FloatingPreview.swift:204`).
- [x] On the floating content's `LivePreview`, add `.accessibilityAction(named: "Mirror")` and `.accessibilityAction(named: "Grid")` that toggle the same values as the buttons.
- [x] Commit `fix(app): reach the floating preview's controls from VoiceOver`.

**c. A shortcut another app already owns.** `setShortcut` ignores `hotKey.register`'s result (`FloatingPreview.swift:71`).
- [x] Add `private(set) var shortcutProblem: String?` to `FloatingPreview`, set in `setShortcut` and `resumeShortcut` when `register` returns false to `Another app already uses \(combo.label). Choose a different shortcut.`, and cleared otherwise.
- [x] Show it in `SettingsView` under the recorder, in the secondary callout style.
- [x] Commit `fix(app): say when the preview shortcut is taken`.

**d. The panel's remembered size.** `sizeBeforeDrag` is set on every move but cleared only inside the snap (`FloatingPreview.swift:106-108, 175-176`).
- [x] In `windowDidMove`, change the guard to `guard snapsToCorners else { sizeBeforeDrag = nil; return }`.
- [x] Commit `fix(app): forget the floating preview's old size when snapping is off`.

**e. Decode the mouse picture once.** `ButtonMap.swift:20` calls `NSImage(contentsOfFile:)` in `body`, so every hover decodes the file again; if the file is gone the view spins forever.
- [x] In `ButtonsModel.loadArt`, decode on the queue and publish `private(set) var artImage: NSImage?` with `art`. A file that won't decode counts as a failure (`artUnavailable = true`). `ButtonMap` reads `buttons.artImage`.
- [x] Cache `AppInfo.name` and `AppInfo.icon` (`ButtonsModel.swift:210-218`) in a `@MainActor` static dictionary keyed by bundle id.
- [x] Commit `perf(app): decode the mouse picture once`.

**f. Labels for VoiceOver.** The "Reset" and "Auto" buttons and the action menus aren't tied to their row (`MousePanelView.swift:462`, `CameraPanelView.swift:668`, `ButtonMap.swift:419-425`).
- [x] Add `.accessibilityLabel` that includes the row or control title: `Reset \(title)`, `Auto \(title)`, and `\(control name), \(current action)` on the menus.
- [x] Commit `fix(app): name the reset, auto and action controls for VoiceOver`.

**g. Reduce Motion on the corner snap.**
- [x] In `snapToNearestCorner`, pass `animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`.
- [x] Commit `fix(app): snap the floating preview without animation under Reduce Motion`.

---

## Phase end

### Task 22: checks and sign-off

- [x] Run code-simplifier over the phase's changes; commit each change it makes on its own.
- [x] `cargo fmt --check`, `cargo clippy -p mxbar-bridge --all-targets -- -D warnings`, `cargo test -p mxbar-bridge`.
- [x] `scripts/test-app.sh`; Debug and Release builds with no Swift warnings.
- [x] `git diff 73eb37c0 --stat -- crates/ ':!crates/mxbar-bridge'` prints nothing: no upstream crate changed.
- [ ] With the user's go-ahead, `scripts/install.sh`, then the user checks on hardware:
  - the mice and camera work as before, and a haptic panel press opens Mission Control;
  - in Terminal, `pkill -f "MXBar Agent.app/Contents/MacOS/openlogi-agent"`: the mice return within about 10 seconds, and `pgrep -f openlogi-agent` shows one process;
  - with MXBar Agent switched off in Input Monitoring and the agent restarted, MXBar shows "MXBar Agent needs Input Monitoring"; switching it back on clears the notice;
  - ⌘⇧4 can be given to a button and takes a screenshot;
  - a failed change (set a value with the mouse switched off) leaves its error on screen;
  - the Group D items that needed hardware.
- [x] Record results under a `## Results` heading in this file, including each Group D item as "fixed" or "not reproduced", and add Phase 7 to `PLAN.md`.

## Not in this phase

- `CameraLive.watch` ignoring a replug that keeps the same camera ID (`CameraLive.swift:18`): low confidence, never seen.
- Stopping the camera when the main window is minimised or hidden.
- Putting the relaunched agent back under launchd's supervision. That would need an upstream change; Task 6 covers the effect.
- The three leftovers listed in `docs/plans/phase-5.md`.

## Results

Built on branch `phase-7`, 22 Dec 2026. At `deb52d3a`: formatting and Clippy clean, 105 bridge tests and 45 app tests pass, Debug and Release builds with no Swift warnings, no upstream crate changed, installed with `scripts/install.sh`.

### Group D

| Task | Result |
|---|---|
| 16: keyboard slider changes | Not checked (skipped). No change. The new Pan and Tilt sliders save the same way. |
| 17: switches bouncing | Not checked: no MX Anywhere 3S to hand. No change. |
| 18: "In use by another app" | Not reproduced. No change. |
| 19: ⌘1 and ⌘2 disabled | Not reproduced: both items were enabled with the mock agent. No change. |
| 20: window at login | Not checked yet: the next login. No change. |

### Checks with the mock agent and the Brio

Passed: no permission notice, device pictures, the button map after `disconnect`, menu items, the camera staying on while the page lays out and resizes, and fast resolution and frame rate picks.

One press of ⌃⌥⌘P opened two preview panels because two copies of MXBar were running (the installed one and the Xcode one).

### Hardware checks

| Check | Result |
|---|---|
| Mice, camera, haptic panel | Pass |
| Agent stopped with `pkill` | Back in about 5 seconds |
| Input Monitoring off | The home page showed the notice. Clearing it after turning it back on wasn't reported. |
| Mouse page opened asleep, then woken | Pass |
| Per-app scroll speed on the real mouse | Pass. A slider jumping back mid-drag wasn't checked separately. |
| Shortcut with Shift | Skipped; covered by unit tests only |
| Failed change staying on screen | Skipped; covered by unit tests only |

### Changes to the plan

- Task 23 was added: no defaults are saved under a receiver slot's key.
- Task 7 writes defaults only for a mouse that is awake and has reported its identity.
- Task 2's `has_identity` now means exactly that, so the button map is read again when a sleeping mouse wakes.
- Task 11 records `Shift+Cmd+4`, in the order the recorder already used; the agent ignores the order.
- Task 21 ran before Group D, so the manual checks fit in one sitting.
- The final review added the Login Items approval notice to the main window, and disables the preview pickers while the preview restarts.

### Left for later

- A button changed while its mouse is asleep is saved under the receiver slot and may have no effect once it wakes (older than this phase).
- "Save as New…" with an existing camera profile name overwrites that profile (older than this phase).
- Camera errors can still be cleared by an automatic refresh.
- The "Another app already uses…" message is unlikely to appear: macOS lets two apps register the same shortcut.
- With the agent unregistered in a Debug build, or removed after launch, the home page shows no notice saying why.
- While MXBar is open it restarts an agent you quit. To run Logi Options+, quit MXBar first or turn MXBar Agent off in Login Items.
