# MXBar: Claude Code instructions

MXBar is a personal fork of OpenLogi (github.com/AprilNEA/OpenLogi). It adds a native SwiftUI macOS app and a Rust bridge on top of the **unchanged** OpenLogi agent, for exactly three MX devices: MX Master 4 for Mac (Logi Bolt), MX Anywhere 3S (Bluetooth) and MX Brio. A Neewer GL25B key light belongs to the camera: it's how the MX Brio's picture is lit, not a device MXBar manages (through its USB dongle, light control only). The full plan, phases and decisions are in `PLAN.md`. Read it before starting any phase.

The app is shown as **Emmex** (owner's rename, 23 Dec 2026): the built app is `Emmex.app` with `Emmex Agent.app` inside it, and everything the user reads says Emmex. The project, repository, code, targets, bundle identifiers (`com.bwarren85.mxbar…`) and these documents keep the name MXBar. New user-facing text says Emmex; don't rename the rest.

## Precedence

Upstream's `AGENTS.md` (loaded through `.claude/CLAUDE.md`) still governs the upstream crates, and its rules on the IPC wire format apply to anything the bridge touches. For `app/`, `crates/mxbar-bridge/`, `docs/` and fork workflow, **this file wins** where the two conflict. Ignore upstream's GPUI, Linux, Windows, release-plz and PR-workflow guidance; this fork doesn't ship releases or open PRs upstream.

## Hard rules

- **Don't modify upstream crates.** The only permitted upstream edit is adding `crates/mxbar-bridge` to `members` in the root `Cargo.toml`. If something seems to need an upstream change, stop and ask.
- The bridge connects with `openlogi_ipc::client::connect_as(ClientKind::Gui)` and uses `openlogi_ipc::client::Observer` for observe loops. Never call `declare_client`, `observe`, or compare `PROTOCOL_VERSION` directly (upstream's ast-grep guards forbid it).
- Config changes go through `openlogi-core` types, then `reload_saved_config_with_verdict` over IPC. Never read or write the TOML from Swift.
- Camera controls go through `openlogi-camera` via the bridge. The live preview is native AVFoundation in Swift.
- Scope is the three MX devices in `PLAN.md`, and the Neewer GL25B key light that lights the camera's picture (light control only). Don't add support, UI or settings for anything else.
- The key light has no page or home card of its own. Its everyday controls are in the menu bar panel; its curve through the day, and the same brightness and temperature sliders, are the Lighting card on the camera page; its city and channel, set once, are a Key light section in Settings (owner's decision, 23 Dec 2026).
- The key light is pure Swift in `app/`: no bridge or upstream code. Its state lives in `UserDefaults`, never in the agent's TOML. The light never reports its state, so MXBar shows what it last sent and never presents it as read back.
- Never bundle or launch `openlogi-overlay`. Never write `ShowActionsRing` as a default; the haptic panel default is Mission Control. Don't offer "Actions Ring" in the action picker.
- Keep the agent's own menu bar item off (`show_in_menu_bar = false`).
- Only change the camera's active format while another app is using it when the user picks a resolution in MXBar. Never on launch, on reconnect, or as a side effect.
- `design/` (OpenLogi icon and DMG art) is proprietary. Don't use it; MXBar has its own icon.

## Workspace and processes

- The project lives at `~/Developer/MXBar`. Stay inside it; don't read or write elsewhere in the home folder. Built apps install to `/Applications`.
- Nothing runs hidden. Long-running processes (dev agent, mock agent, watchers) run in a visible Terminal window, never detached in the background.
- For UI work without hardware, use upstream's mock agent: `cargo run -p openlogi-agent --bin openlogi-agent-mock`. It serves on the dev socket and won't touch the installed agent.
- Only one app can own the Bolt receiver. Quit the OpenLogi agent before running Logi Options+ (Phase 2a), and the reverse.
- Keep Logi Options+ installed until Phase 2a findings are written to `docs/brio-xu.md`.
- Instructions for the user use macOS UI steps, not Homebrew or Docker commands.

## Workflow

- Work one phase at a time with a review checkpoint at the end of each. Don't start the next phase until the user signs off.
- Start each phase in plan mode. Save the agreed plan to `docs/plans/phase-N.md` before writing code, and before handing execution to a smaller model.
- One commit per fix or step, conventional commit format (`feat(app): …`, `fix(bridge): …`, `docs: …`), so any change can be rolled back on its own. No AI attribution in commits.
- Use Context7 for current UniFFI, SwiftUI, AVFoundation and CoreMediaIO docs rather than relying on memory.
- UI work follows `DESIGN.md` and uses the installed SwiftUI skills (`swiftui-macos`, `swiftui-specialist`, `liquid-glass`, the accessibility specialists). Run code-simplifier before each phase's review checkpoint.
- Verify narrowly while iterating (`cargo check -p mxbar-bridge`, focused tests, an Xcode build of the target). Run the broader checks once at phase end.

## Build facts

- Rust: `rust-toolchain.toml` tracks the `stable` channel; the minimum is `rust-version = "1.99"` in the root `Cargo.toml` (edition 2024). Full Xcode is required.
- The bridge builds as a `staticlib` with UniFFI-generated Swift, packaged as an XCFramework the Xcode project links.
- Swift deployment target: macOS 27.
- Sign the app and the agent helper with Xcode's free Personal Team certificate, never ad-hoc, so macOS keeps the Input Monitoring and Accessibility grants across rebuilds. No Developer ID or notarisation unless the user asks.

## Staying in sync with upstream

`scripts/check-upstream.sh` reports how far behind the fork is. A local SessionStart hook (`.claude/settings.json`, not committed) runs it whenever Claude Code opens here. It only reports; sync only when the user asks:

1. `git fetch upstream`, then rebase the fork's commits onto `upstream/master`.
2. Rebuild the bridge. Compile errors here are the expected cost of upstream type changes; fix them in the bridge only.
3. Run the bridge tests and a smoke test against the mock agent.
4. Never resolve a conflict by editing an upstream crate.

## Devices quick reference

- **MX Master 4 for Mac**: Bolt receiver on the Alienware KVM hub. Controls: left, right, middle, back, forward, thumb wheel, gesture button, haptic panel (press force adjustable), button behind the wheel. Easy-Switch unused.
- **MX Anywhere 3S**: Bluetooth only (sometimes through a USB Bluetooth dongle), paired in macOS settings. No pairing UI. Controls: left, right, middle, back, forward, button behind the wheel. No thumb wheel; use hold Back/Forward + wheel for horizontal scroll.
- **MX Brio**: USB on the KVM hub, so it reconnects on every KVM switch. Re-apply the active profile on reconnect, and force HDR off if `docs/brio-xu.md` has the command. FOV presets 90/78/65° use the vendor command or zoom presets. No Show Mode.
- **Neewer GL25B key light** (part of the camera's setup, not a fourth device): Neewer 2.4G USB dongle (vendor `0x0581`, product `0x011D`), plugged into the MacBook. Brightness 0–100% and 2900–7000 K only. One-way: nothing is read back or acknowledged. On is "send a brightness", off is brightness 0; never send the power or toggle commands. Protocol in `docs/plans/phase-8-brief.md`.
