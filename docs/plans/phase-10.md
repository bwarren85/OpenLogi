# Phase 10: the main window's Stage Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the main window's home page and pushed device pages with one stage per device: device tabs in the system toolbar, the device filling the window, settings in floating glass panels, profiles in a bottom bar.

**Architecture:** The window toolbar is the system's (tabs picker, status, Settings, panel toggle). A shared `StageScaffold` lays out a stage, a bottom bar, a banner and a `PanelColumn` of glass panels; the mouse and camera pages feed it their existing content. Models, bridge and agent are untouched.

**Tech Stack:** SwiftUI on macOS 27 (Xcode 27), Liquid Glass (`glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-23-main-window-stage-design.md`. Read it first; this plan argues from it. Agreed 23 Dec 2026.

## Who builds what

The owner asked for subagent-driven execution with the model matched to the task.

| Task | Model | Why |
|---|---|---|
| 1. Glass panels and the macOS 27 target | opus | Liquid Glass look and legibility |
| 2. Layout, notice and opening-device logic | sonnet | Pure functions with tests |
| 3. The window shell | opus | Toolbar, glass banner, scaffold |
| 4. The camera's stage | opus | Glass bottom bar, picture fitting, glow |
| 5. The mouse's stage | opus | Glass apps capsule, away state |
| 6. Docs and dead code | sonnet | Mechanical |
| Each task's review | opus | A fresh reviewer per task |

## Global Constraints

- Deployment target macOS 27.0 for every target in `app/MXBar.xcodeproj`. No `#available` gates for 27.0 APIs.
- Don't modify upstream crates, `crates/mxbar-bridge`, or anything outside `app/`, `docs/`, `scripts/`, `CLAUDE.md`, `DESIGN.md`, `PLAN.md`.
- No change to models' behaviour, to what any setting does, or to the menu bar panel, floating preview or Settings window.
- Never change the camera's format or open a second capture session. The preview view must keep its identity across window resizes, panel show/hide and the camera coming and going, so the camera never restarts as a side effect.
- Glass only on: the settings panels, the bottom bar, the banner, and system toolbar items. Nothing inside a glass panel is glass or a `Material`. Custom glass shapes that are near each other share one `GlassEffectContainer` whose `spacing` is smaller than the layout gap.
- Text styles only, no fixed point sizes; `.monospacedDigit()` on every changing number. Colour only for state (DESIGN.md's State-Only and Accent-for-Choice rules stand).
- Before using a macOS 27 or Liquid Glass API, load the `liquid-glass:liquid-glass` and `swiftui-macos-skill:swiftui-macos` skills and check the signature with Xcode's `DocumentationSearch` or Context7. Don't invent API.
- **Agents may open MXBar's window to look at their work, visibly.** Build the Debug app and open it, look (a screenshot is fine), then quit it; don't leave it running. Never create a hidden, invisible or off-screen window, or any hidden process, that receives real pointer or keyboard input: one swallowed the owner's clicks on 23 Dec 2026. Use `scripts/install.sh` when you need the real, signed app with its permissions (it replaces the installed MXBar, so only run it on a tree that builds and passes its tests). Also verify with the Xcode MCP tools (`BuildProject`, `XcodeRefreshCodeIssuesInFile`, `RenderPreview`), `scripts/test-app.sh`, and `python3 <liquid-glass skill dir>/scripts/check_glass.py app/MXBar --target 27.0`. The owner's eye at the two checkpoints still decides how it looks.
- New Swift files go in `app/MXBar/` (tests in `app/MXBarTests/`); the project uses file-system-synchronised groups, so no project file edit is needed to add one.
- One conventional commit per task (`feat(app): …`, `refactor(app): …`, `docs: …`), no AI attribution.
- Accessibility: every control labelled; one accessibility element for the status item; motion instant under Reduce Motion; the glow and still light off under Reduce Transparency.

## Review Focus

1. **The camera unplugged and replugged while its stage is open** (a KVM switch). Expected: the Lighting panel keeps its selected point and open city search; the rest returns in place; nothing restarts twice. Pinned in Task 4 (structure: one `LightingCard` identity in both states) and checked by the owner.
2. **The window dragged across the narrow threshold, or the panels hidden, while the picture is live.** Expected: the picture keeps running without a blink. Pinned by `StageLayout` tests (Task 2) and by Task 3's rule that `StageScaffold` keeps one stage subtree in every layout.
3. **A fresh launch, a login launch, and the panel's warning line.** Expected: the camera and key light don't start unless the Brio's tab is chosen. Pinned by `DeviceIDOpeningTests` (Task 2).
4. **A mouse that vanishes while its tab is open.** Expected: the tab stays selected and dimmed, the stage shows it away, and it returns in place. Pinned by `DevicePageKindTests` (Task 3).
5. **Several problems at once** (agent not running, a permission missing, a refused change). Expected: one banner, in the spec's order, with the others reachable. Pinned by `WindowNoticeTests` (Task 2).

---

### Task 1: Glass panels and the macOS 27 target

The owner's checkpoint follows this task: they install the build and judge the panels by eye. Nothing after it is built until they pass it.

**Files:**
- Modify: `app/MXBar.xcodeproj/project.pbxproj` (every `MACOSX_DEPLOYMENT_TARGET = 26.0` to `27.0`)
- Modify: `scripts/build-bridge.sh`, `scripts/build-agent.sh` (`MACOSX_DEPLOYMENT_TARGET=27.0`)
- Modify: `CLAUDE.md` (the "Swift deployment target" line)
- Modify: `app/MXBar/DesignKit.swift`, `app/MXBar/CameraPanelView.swift`, `app/MXBar/MousePanelView.swift`, `app/MXBar/LightCurveChart.swift`, `app/MXBar/LightingCard.swift` (only if it draws a material)
- Create: `app/MXBar/PanelColumn.swift`

**Interfaces:**
- Produces, in `DesignKit.swift`:
  - `Design.panelRadius: CGFloat = 16`, `Design.panelGap: CGFloat = 10`, `Design.panelColumnWidth: CGFloat = 360`
  - `extension View { func glassPanel(padding: CGFloat = 14) -> some View }`: padding, then `.glassEffect(.regular, in: .rect(cornerRadius: Design.panelRadius, style: .continuous))`
- Produces, in `PanelColumn.swift`:
  - `struct PanelColumn<Content: View>: View { init(@ViewBuilder content: () -> Content) }`: a vertical `ScrollView` `Design.panelColumnWidth` wide holding a `GlassEffectContainer` around a `VStack(spacing: Design.panelGap)`, with a top edge treatment so panels fade before the toolbar (the system scroll edge effect if it does this, else a mask)
  - `struct StillLight: View`: a fixed, neutral grey radial light sized to sit behind a `PanelColumn`; clear under Reduce Transparency

- [ ] **Step 1: Raise the target.** Change the three places above to 27.0 and replace `CLAUDE.md`'s line with `- Swift deployment target: macOS 27.`. Run `scripts/build-bridge.sh`, then `BuildProject`. Expected: builds, with any new deprecation warnings listed in your report.
- [ ] **Step 2: Add `glassPanel`, `PanelColumn` and `StillLight`** as specified.
- [ ] **Step 3: Move settings onto glass.** `SettingsCard` and `DisclosureCard` use `glassPanel(padding: 14)` in place of `card(padding: 14)`. In `CameraPanelView` and `MousePanelView`, replace each settings `ScrollView { VStack(spacing: 16) … }` with `PanelColumn { … }` over a `StillLight`, in both the wide and narrow layouts (narrow may keep the column full width). The "Reading the camera…" row becomes a `glassPanel`. `card()` stays for what isn't a settings panel (preview card, notices) until later tasks remove those.
- [ ] **Step 4: Remove glass-on-glass.** Inside anything now on a glass panel, replace `.regularMaterial` backgrounds (the light curve's value tags in `LightCurveChart.swift`) with a fill that stays legible on glass. Review secondary text inside panels against the liquid-glass skill's `references/05-accessibility.md`: where the skill's measured contrast says secondary fails on glass, use primary with a lighter weight or smaller style.
- [ ] **Step 5: Add `#Preview`s** in `PanelColumn.swift` showing a column of three representative panels (a slider row, a switch row, a segmented picker, a note) over (a) `StillLight` on the window background and (b) a bright photographic gradient, each in dark and light appearance. Render each with `RenderPreview` and look at the images. Fix what's illegible.
- [ ] **Step 6: Verify.** `BuildProject` clean; `scripts/test-app.sh` passes with the same count as before; `check_glass.py app/MXBar --target 27.0` reports no errors. Run the `xcode-integration:accessibility-sufficient-contrast-specialist` skill on `DesignKit.swift` and `PanelColumn.swift` and include its findings in your report.
- [ ] **Step 7: Commit.** `feat(app): put settings on glass panels and target macOS 27`

**Owner checkpoint (blocking).** The controller asks the owner to run `scripts/install.sh` from Terminal and look at both device pages: text on the panels in dark and light appearance, with System Settings' Liquid Glass slider at its clearest, and scrolling the camera's panels beside the live picture. Pass: go on. Fail: replace `PanelColumn`'s many glass shapes with one glass panel holding `card()`-filled groups (the spec's fallback), commit as `fix(app): one glass panel with filled groups`, and ask again.

---

### Task 2: Layout, notice and opening-device logic

**Files:**
- Create: `app/MXBar/StageLayout.swift`, `app/MXBar/WindowNotice.swift`
- Modify: `app/MXBar/DeviceID.swift`
- Test: `app/MXBarTests/StageLayoutTests.swift`, `app/MXBarTests/WindowNoticeTests.swift`, `app/MXBarTests/DeviceIDOpeningTests.swift`

**Interfaces:**
- Produces:

```swift
struct StageLayout: Equatable {
    enum Panels: Equatable { case hidden, beside, over }
    /// Below this window width the panels float over the stage.
    static let narrowWidth: CGFloat = 860
    let panels: Panels
    init(windowWidth: CGFloat, panelsShown: Bool)
    /// The largest size with `aspect` (width / height) that fits `size`.
    static func fitted(aspect: CGFloat, in size: CGSize) -> CGSize
}

struct WindowNotice: Equatable, Identifiable {
    enum Kind: Equatable { case agentNotRunning, agentSetup, permission, loginApproval, refusedChange, asleep }
    let kind: Kind
    let title: String
    let message: String?
    var id: String { get }          // unique within one list
    var isProblem: Bool { get }     // false only for .asleep
    /// App-wide problems first, then the open device's, in the spec's order.
    static func list(agentRecovery: (title: String, message: String)?,
                     agentSetupProblem: String?,
                     permission: PermissionNotice?,
                     needsLoginApproval: Bool,
                     refusedChanges: [String],
                     mouseIsAsleep: Bool) -> [WindowNotice]
}

extension DeviceID {
    /// The device a fresh launch opens on: the one asked for if it's shown,
    /// else the first shown. Never remembered across launches.
    static func opening(requested: DeviceID?) -> DeviceID
}
```

Copy for the fixed notices comes from today's `Notices.swift` and `MousePanelView`: "MXBar Agent couldn't be set up", "MXBar needs to be allowed in Login Items" with "Until then the mice keep their default buttons after you log in.", and "Asleep or out of range" with "Move the mouse to wake it. Until then, settings stored on the mouse can't change."

- [ ] **Step 1: Write the failing tests.**

```swift
struct StageLayoutTests {
    @Test func panelsSitBesideAWideStage() {
        #expect(StageLayout(windowWidth: 1280, panelsShown: true).panels == .beside)
        #expect(StageLayout(windowWidth: 860, panelsShown: true).panels == .beside)
    }
    @Test func panelsFloatOverANarrowStage() {
        #expect(StageLayout(windowWidth: 859, panelsShown: true).panels == .over)
    }
    @Test func hiddenPanelsAreHiddenAtAnyWidth() {
        #expect(StageLayout(windowWidth: 1280, panelsShown: false).panels == .hidden)
        #expect(StageLayout(windowWidth: 600, panelsShown: false).panels == .hidden)
    }
    @Test func aPictureFitsWithoutCropping() {
        #expect(StageLayout.fitted(aspect: 16.0 / 9, in: CGSize(width: 1600, height: 1000)) == CGSize(width: 1600, height: 900))
        #expect(StageLayout.fitted(aspect: 16.0 / 9, in: CGSize(width: 1600, height: 450)) == CGSize(width: 800, height: 450))
        #expect(StageLayout.fitted(aspect: 16.0 / 9, in: .zero) == .zero)
    }
}

struct WindowNoticeTests {
    @Test func nothingWrongIsNoNotice() {
        #expect(WindowNotice.list(agentRecovery: nil, agentSetupProblem: nil, permission: nil,
                                  needsLoginApproval: false, refusedChanges: [], mouseIsAsleep: false).isEmpty)
    }
    @Test func appWideProblemsComeBeforeTheDevices() {
        let permission = AgentPermissions(inputMonitoring: false, accessibility: true, deviceBlocked: false).notice
        let list = WindowNotice.list(agentRecovery: ("MXBar Agent isn’t running", "Start it."), agentSetupProblem: "No.",
                                     permission: permission, needsLoginApproval: true,
                                     refusedChanges: ["The mouse didn’t take that."], mouseIsAsleep: true)
        #expect(list.map(\.kind) == [.agentNotRunning, .agentSetup, .permission, .loginApproval, .refusedChange, .asleep])
        #expect(Set(list.map(\.id)).count == list.count)
    }
    @Test func onlyASleepingMouseIsNotAProblem() {
        let list = WindowNotice.list(agentRecovery: nil, agentSetupProblem: nil, permission: nil,
                                     needsLoginApproval: false, refusedChanges: ["x", "y"], mouseIsAsleep: true)
        #expect(list.map(\.isProblem) == [true, true, false])
    }
}

struct DeviceIDOpeningTests {
    @Test func aFreshLaunchOpensOnTheFirstDevice() {
        #expect(DeviceID.opening(requested: nil) == DeviceID.shown[0])
        #expect(DeviceID.opening(requested: nil) != .brio)
    }
    @Test func aShownDeviceCanBeAskedFor() {
        #expect(DeviceID.opening(requested: .brio) == .brio)
    }
    @Test func aDeviceTheWindowLeavesOutIsNotOpened() {
        let hidden = DeviceID.allCases.first { !DeviceID.shown.contains($0) }
        if let hidden { #expect(DeviceID.opening(requested: hidden) == DeviceID.shown[0]) }
    }
}
```

If `AgentPermissions`' memberwise initialiser differs, build it the way `PermissionNoticeTests.swift` does.

- [ ] **Step 2: Run `scripts/test-app.sh`.** Expected: fails to compile, the three types are missing.
- [ ] **Step 3: Implement** the three interfaces.
- [ ] **Step 4: Run `scripts/test-app.sh`.** Expected: passes, ten more tests than before.
- [ ] **Step 5: Commit.** `feat(app): add the stage's layout, notice order and opening device`

---

### Task 3: The window shell

**Files:**
- Rewrite: `app/MXBar/MainWindow.swift`
- Create: `app/MXBar/StageScaffold.swift`, `app/MXBar/WindowBanner.swift`, `app/MXBar/DeviceStatusItem.swift`
- Modify: `app/MXBar/AgentModel.swift`, `app/MXBar/DevicePageKind.swift`, `app/MXBar/MXBarApp.swift`, `app/MXBar/MenuPanel.swift`, `app/MXBar/CameraPanelView.swift`, `app/MXBar/MousePanelView.swift`, `app/MXBar/Notices.swift`
- Test: `app/MXBarTests/DevicePageKindTests.swift`

**Interfaces:**
- Consumes: `StageLayout`, `WindowNotice.list`, `DeviceID.opening(requested:)` (Task 2); `PanelColumn`, `StillLight`, `glassPanel` (Task 1).
- Produces:
  - `AgentModel.selection: DeviceID` (no longer optional), initially `DeviceID.opening(requested: launchPage)`.
  - `DevicePageKind` gains `case mouseAway` and a non-failable `init(_ id: DeviceID, isFound: Bool)`; `AgentModel.page(of:) -> DevicePageKind`; `hasPage` is deleted.
  - `struct StageScaffold<Backdrop: View, Stage: View, BottomBar: View, Panels: View>: View` with
    `init(deviceNotices: [WindowNotice], dismiss: @escaping (WindowNotice) -> Void, @ViewBuilder backdrop: () -> Backdrop, @ViewBuilder stage: () -> Stage, @ViewBuilder bottomBar: () -> BottomBar, @ViewBuilder panels: () -> Panels)`.
    `panels` is the content of a `PanelColumn`. The scaffold reads `@AppStorage("panelsHidden")` and the window width, builds a `StageLayout`, and lays out: backdrop behind everything; the stage in the area left of the panels when `.beside`, full width otherwise; the bottom bar centred under the stage; the banner centred above it, pushing the stage down; the column at the trailing edge, floating over the stage when `.over`; `StillLight` always sits behind the column and the backdrop is drawn over it, so an opaque backdrop (the glow) hides it and an empty one leaves it showing; it fades with the column.
  - `struct WindowBanner: View { init(notices: [WindowNotice], dismiss: @escaping (WindowNotice) -> Void) }`: one glass capsule for `notices[0]`.
  - `struct DeviceStatusItem: View { init(id: DeviceID) }`.

- [ ] **Step 1: Update `DevicePageKindTests`** to the new rule and watch it fail:

```swift
@Test(arguments: [DeviceID.master, .anywhere])
func aMouseKeepsItsPageWhenItIsNotFound(id: DeviceID) {
    #expect(DevicePageKind(id, isFound: true) == .mouse)
    #expect(DevicePageKind(id, isFound: false) == .mouseAway)
}
```

(`theBrioAlwaysHasOne` stays.)

- [ ] **Step 2: Model changes.** Make the `DevicePageKind` and `AgentModel` changes above. `MenuPanel`'s warning line stops setting `selection`. Fix every caller.
- [ ] **Step 3: `StageScaffold`.** One stage subtree in every layout: change frames and alignment, never swap between two copies of `stage`, so a live preview inside keeps its identity. Showing and hiding the column animates (instant under Reduce Motion). The banner and bottom bar are custom glass and share a `GlassEffectContainer` only with each other, not with the column.
- [ ] **Step 4: `WindowBanner`.** A glass capsule: symbol (yellow `exclamationmark.triangle.fill` when `isProblem`, `moon.zzz.fill` for `.asleep`), the title on one line, and at most one button. Clicking the capsule opens a popover listing every notice in `notices` with its full message and all of today's buttons for its kind: Open Login Items (`.agentSetup`, `.loginApproval`), Open Privacy & Security and Ask Again (`.permission`, as `PermissionNoticeView` does today), Dismiss (`.refusedChange`, calling `dismiss`). When `notices.count > 1` the capsule shows the count. Move the button logic out of `Notices.swift`'s card views into the popover and delete those views.
- [ ] **Step 5: `DeviceStatusItem`.** What the spec's Toolbar section lists for each state, built from today's `AgentModel.status(of:)`, `transport(of:)`, `brioLiveLabel`, the mouse's battery (`BatteryMeter`) and `TransportBadge`, plus the preview's active resolution and frame rate while `preview.status == .running` (formatted "1080p · 30"). `.accessibilityElement(children: .combine)`.
- [ ] **Step 6: `MainWindow`.** No `NavigationStack`. Body switches on `model.page(of: model.selection)` and shows the mouse or camera page. Toolbar, title removed: a `Picker` of `DeviceID.shown` bound to `model.selection` with `.pickerStyle(.tabs)` at the leading side, each tab a status dot and the name; flexible `ToolbarSpacer`; `DeviceStatusItem` as its own item; `SettingsLink`; a toggle for `panelsHidden` (`sidebar.trailing`, "Hide Settings Panels"/"Show Settings Panels"). Check with `DocumentationSearch` which `ToolbarItem` placement puts the picker beside the window controls on macOS 27, and whether the tabs style draws a coloured dot; if it won't, use a small symbol whose shape differs by state so colour isn't the only signal. Keep `.showsInDock()` and the `retryMissing()`/`loginItems.refresh()` calls `HomeView` made on appear. Delete `HomeView`, `HomeHeader`, `DeviceCard`, `CardButtonStyle`, `DeviceView`.
- [ ] **Step 7: Host the pages in the scaffold, minimally.** In `CameraPanelView` and `MousePanelView`, drop the width-measuring wide/narrow code and the `DeviceHeader`/`MouseHeader`, `ProblemBanner` and `NoticeCard` uses; return `StageScaffold(…)` with today's remaining stage content as `stage`, an empty bottom bar, and today's settings as `panels`. Each page builds its `deviceNotices` with `WindowNotice.list` (app-wide inputs from `AgentModel` and `LoginItems`, its own models' problems as `refusedChanges`) and maps `dismiss` back to the right model's `dismissProblem`. Tasks 4 and 5 finish the stages.
- [ ] **Step 8: Commands** in `MXBarApp`: delete "All Devices" (⌘0); the ⌘1… buttons lose `.disabled`; add the panel toggle to the View menu with ⌃⌘I, sharing `@AppStorage("panelsHidden")`. Set a `windowResizability`/minimum size at which the toolbar items and a bottom bar don't collide (start at 720 by 480 and adjust from previews).
- [ ] **Step 9: Verify.** `BuildProject` clean, `scripts/test-app.sh` passes, `check_glass.py` clean. `RenderPreview` a `#Preview` of `WindowBanner` with one and with three notices, and of `StageScaffold` with placeholder content at 1280 and 760 wide with panels shown and hidden; look at each image.
- [ ] **Step 10: Commit.** `feat(app): replace the home page with device tabs and a stage`

---

### Task 4: The camera's stage

**Files:**
- Modify: `app/MXBar/CameraPanelView.swift`
- Create: `app/MXBar/CameraBottomBar.swift`, `app/MXBar/PictureGlow.swift`

**Interfaces:**
- Consumes: `StageScaffold`, `StageLayout.fitted(aspect:in:)`, `glassPanel`.
- Produces: `struct CameraBottomBar: View { init(panel: CameraPanel) }`; `struct PictureGlow: View` (the blurred, dimmed copy of the picture, clear when the picture isn't running or under Reduce Transparency).

- [ ] **Step 1: The picture.** The stage is `LivePreview` at the stream's aspect ratio, fitted to the stage's area and never cropped, with `FramingGestures`, continuous corners, and the existing hint and placeholder. The card around it goes.
- [ ] **Step 2: The glow.** `PictureGlow` as the scaffold's backdrop. It must draw from the preview that's already running (read `CameraPreview.swift` and `CameraPreviewView.swift` for what the session can feed a second layer without a second session or a format change). When it draws, it's opaque and fills the window. If it can't be done within those rules, make `PictureGlow` render nothing and say so in your report; the scaffold's `StillLight` then shows. One type, so it can be swapped later.
- [ ] **Step 3: `CameraBottomBar`.** Two glass groups in one `GlassEffectContainer`, centred: (1) profiles: "Custom" (selected, inert) when `panel.activeProfile == nil`, then one entry per `panel.profiles`, applying on click, then a trailing menu with Save as New…, Rename… and Delete (the last two only for a selected profile that isn't built in), reusing `ProfileCard`'s alert flow; inside `ViewThatFits`, with a single capsule whose menu lists the same entries as the narrower alternative. (2) Mirror, Grid and Pop Out, with today's labels, symbols, help and disabled rule. The profile note becomes the group's `.help`. Delete `ProfileCard`.
- [ ] **Step 4: Framing panel.** Move the resolution and frame rate pickers (with their bindings, disabled rule and the three explanatory notes and slow-link warning) from `PreviewCard` into `FramingCard` as rows. Delete `PreviewCard`. Panel order: Framing, Lighting, Exposure, Colour, Focus.
- [ ] **Step 5: Without the camera.** The stage is a placeholder the picture's shape and place: the camera symbol, "The camera isn’t connected", "Plug it in over USB to see its picture and controls. The light can be set up without it." No bottom bar; `LightingCard` is the only panel. `LightingCard` must be the same view identity with and without the camera (it is today: keep it outside the `if let panel` branches).
- [ ] **Step 6: Verify.** `BuildProject`, `scripts/test-app.sh`, `check_glass.py`. `RenderPreview` `CameraBottomBar` with three profiles and with twelve; look at both.
- [ ] **Step 7: Commit.** `feat(app): put the camera's picture on the stage`

---

### Task 5: The mouse's stage

**Files:**
- Modify: `app/MXBar/MousePanelView.swift`, `app/MXBar/ButtonMap.swift`

**Interfaces:**
- Consumes: `StageScaffold`, `DevicePageKind.mouseAway`.
- Produces: `AppProfileBar` becomes the bottom bar: `struct AppProfileBar: View { init(appScroll: AppScrollModel?) }` drawing one glass capsule.

- [ ] **Step 1: The stage.** `ButtonMap` centred and as large as fits; the loading and Try Again states in its place. An empty backdrop, so only the scaffold's `StillLight` shows, behind the column.
- [ ] **Step 2: The apps capsule.** One `Menu` in a glass capsule (`.buttonStyle(.glass)` or `glassEffect`, whichever the docs give for a menu label on macOS 27): its label is "All Apps" or the app's icon and name; its items are All Apps, a divider, every app (with today's "(scrolling)" mark), a divider, Add App… (today's `chooseApp`), and Remove <App>’s buttons / buttons and scrolling (today's confirmation dialog). Menu item icons need `.labelStyle(.titleAndIcon)` on macOS 27. The legend line shows directly above the capsule while an app is open.
- [ ] **Step 3: Away.** For `.mouseAway`: the device's render if cached, else its symbol, dimmed, in the stage; no bottom bar; no panels. A sleeping mouse keeps its map and panels, as today.
- [ ] **Step 4: Verify.** `BuildProject`, `scripts/test-app.sh`, `check_glass.py`.
- [ ] **Step 5: Commit.** `feat(app): put the mouse's buttons on the stage`

---

### Task 6: Docs and dead code

**Files:**
- Modify: `DESIGN.md`, `PLAN.md`, `app/MXBar/DesignKit.swift` and any file with code no longer referenced

- [ ] **Step 1: Dead code.** Delete what nothing references now (candidates: `DeviceHeader`, `PageTitle`, `MouseHeader`, `DevicePage`, `ProblemBanner`, `NoticeCard`, `DeviceTile`, `card()` if unused, `AgentModel.brioStatus`). Check each with a project-wide search before deleting; keep anything the menu bar panel, floating preview or Settings still use. `BuildProject` and `scripts/test-app.sh` must pass.
- [ ] **Step 2: `DESIGN.md`.** Rewrite the parts the spec's Docs section lists so they describe what was built (read the final code, not this plan): Overview's window sentences, Layout (main window, device page, camera page), Elevation & Depth, Navigation, Device Header, Cards, Inputs where rows moved, Do's and Don'ts, and the front matter's components that no longer exist. Leave the menu bar panel, floating preview, key light and menu bar icon sections alone. Plain British English in the document's existing voice.
- [ ] **Step 3: `PLAN.md`.** Add "Phase 10: the main window's stage (added 23 Dec 2026)" after Phase 9, and a Phase 10 block in the decisions log: stage layout, macOS 27 only (MXBar no longer runs on macOS 26), a fresh launch opens on the first device, glass settings panels, and that the window shows `DeviceID.shown`.
- [ ] **Step 4: Commit.** `refactor(app): remove the home page's leftovers` and `docs: the main window's stage`

---

## After the tasks (controller)

1. Run code-simplifier over the phase's changes; commit separately if it changes anything.
2. Run the VoiceOver, Dynamic Type and contrast specialist skills over `MainWindow.swift`, `StageScaffold.swift`, `WindowBanner.swift`, `DeviceStatusItem.swift`, `CameraBottomBar.swift`, `MousePanelView.swift`; fix findings, one commit each.
3. Whole-branch review by a fresh opus reviewer against the spec and this plan's Review Focus.
4. Owner's review checkpoint: `scripts/install.sh`, then the Review Focus list by hand (unplug and replug the Brio on its stage; resize across the narrow width with the picture live; quit and relaunch after leaving the window on the Brio; switch the KVM with the mouse's tab open; quit the agent to see the banner), plus the glow.
5. Delete `.tmp/mockups/` and confirm `git status` is clean.

---

## Results

Built on 23 Dec 2026; install, hardware checks and sign-off pending. Nothing has been seen with the real MX Brio or a real mouse yet: the mock agent stood in for the mice, and still images for the camera's picture.

Checks so far: `scripts/test-app.sh` (274 tests) and a Debug build with no Swift warnings. Nothing under `crates/` changed.

The tasks ran in the order 1, 2, 3, 5, 4, 6: the mouse's stage could be checked on the mock agent, and the camera's couldn't.

| Task | What was built | Commit |
|---|---|---|
| 1 | Settings on separate glass panels in a scrolling column, a still grey light behind them, and the macOS 27 target | `23f91d22`, `f519df49`, `27fa9347`, `bd9a6b4f` |
| 2 | `StageLayout`, `WindowNotice` and the device a fresh launch opens on | `86d512fa` |
| 3 | The window: device tabs, status and panel toggle in the toolbar, `StageScaffold`, the glass banner; the home page goes | `7f0415d9`, `1753d53b` |
| 5 | The mouse's stage: the button map as large as fits, the apps capsule, and the away state | `84834731` |
| 4 | The camera's stage: the whole picture, its glow, and the bottom bar; resolution and frame rate move to Framing | `19a26031`, `b4715173` |
| 6 | The home page's leftovers removed; `DESIGN.md` and `PLAN.md` | `6f67101a`, `e0025d76`, `e6b4c86d`, `701cad31` |
| After | The simplification pass | `cfecae72` |
| After | The accessibility pass: VoiceOver labels, contrast, Reduce Motion | `b18ce785`, `e220df13`, `4b3b1473` |
| After | Fixes from the whole-branch review, below | `92099c69`, `4aa22903`, `e7c84453`, `e099409f`, `46047a1c`, `8d8f1e82` |

The owner's checkpoint after Task 1: the separate glass panels were approved, seen on the mouse's page. The still light behind them was too much, so it was cut to half strength, and approved at that.

What the review's fixes did:
- In a narrow window, the wheel over a panel that floats over the picture is left to the panel. The picture takes the wheel, drags, pinches and double-clicks only where no panel covers it.
- Choosing another tab in the middle of a drag or pinch on the picture saves what it had set and forgets the gesture.
- The glow is clear while the camera's page is hidden, even if the floating preview keeps the camera running.
- The highlighted city in the Lighting panel's search has black or white text, whichever reads on the accent colour.
- Two notes on the mouse's page name panels that exist, and the banner's titles about MXBar Agent no longer end in a full stop.

Differences from the plan, and choices made while building:
- `PanelColumn` fades its panels at the top with a gradient mask. Both of the system's scroll edge styles drew a hard-sided band in the title bar.
- The camera's page stays in the window after its first visit, out of sight, and lets go of the camera while hidden. The preview and the Lighting panel are then the same ones when its tab is chosen again.
- Tabs show their state by a mark's shape: ● connected, ◉ live, ○ away. A system tab can't draw a coloured dot. An away tab isn't dimmed.
- The smallest window is 720 by 540, not 720 by 480.
- The bottom bar is `CameraBottomBar(panel: CameraPanel?)`. Mirror, Grid, Pop Out, Resolution and Frame rate are there whenever the camera is connected, even if its settings can't be read.
- Selected chips have black or white text, whichever reads on the accent colour. On the default blue that's black.
- When the panels float over the stage, the banner, the bottom bar and the stage's messages are centred in what they leave. The "Zoom in first to move the picture" hint is not: it stays centred on the whole picture, so the panels can cover part of it in the narrowest window.
- An app file that a test uses has to be listed in the project's `membershipExceptions`, so the project file did change, which the plan said it wouldn't.
- `RenderPreview` didn't work on this Mac at any point. The work was looked at in the running app instead.

For the owner to decide:
- The panels move over the stage below 860 pt. Between 860 and about 915 pt they sit beside it, and the mouse's callouts overlap the mouse. Raising the threshold would cover part of the camera's picture in more windows.
- Below 860 pt, panel text over the picture measured 3.3 to 3.4:1 in dark appearance at the clearest Liquid Glass setting, under the 4.5:1 it should have. Dimming the picture under the panels would fix it.

Not done, for later:
- Three `#available(macOS 27, *)` checks in `StatusItem.swift` are now always true.
- The MX Brio's render is still fetched, though nothing shows it.
- `DisclosureCard` clips tight to its content, which may cut off focus rings.

Still to check, on the installed app with the real camera and mice:
- Unplug and replug the Brio on its stage: the picture, bar and panels return in place, and the Lighting panel keeps its selected point and open city search.
- Resize across 860 pt, and hide and show the panels, with the picture live: it never blinks or restarts.
- In a window under 860 pt with the panels showing, scroll with the pointer on a panel over the live picture: the panel scrolls and the camera doesn't zoom. Then scroll on the uncovered part: it zooms. Try it too after showing the panels with ⌃⌘I under a pointer that stays still.
- Drag the picture and press ⌘1 before letting go: the framing is kept, and the next drag starts from there.
- Quit and relaunch after leaving the window on the Brio: it opens on the MX Master 4, and the camera and key light stay off.
- Switch the KVM with the mouse's tab open: the tab stays, the stage shows the mouse away, and it returns in place.
- Quit the agent: the banner shows.
- The glow: how it looks, whether it stays smooth at 4K and 60 fps, and mirroring on both the picture and the glow.
- The owner's sign-off.

### The owner's review on the hardware, 23 Dec 2026

With the real MX Brio and MX Master 4: no restart on resize, on hiding the panels or on switching tabs; the glow, the bottom bar, the Framing panel, the KVM switch, the mouse's page and relaunch all passed. Scrolling over a panel scrolls the panel, and the camera zooms only under the pointer on the uncovered picture. 277 tests pass. Not yet answered: the two decisions above, and the sign-off.

What the review changed:

| What | Commit |
|---|---|
| The camera's picture drew small in its frame until the window was resized. A video layer made before the session had its picture draws it wrongly, so each start of the camera gets a new one, joined just after its view is on screen | `8c44402a`, `0072da8b`, `fcc6e7e6` |
| The mouse takes at most 78% of its stage's height, clear of the tabs and the apps capsule | `1ad7a08f` |
| The window opens at 1500 by 895 the first time, then where and at the size it was left | `d1bb2e7f`, `f226d080` |
| The light's default curve has ten points and follows the sun; up to 12 points | `ac89b9a5` |
| The curve's chart is 150 pt tall with smaller points, and a tag under the pointer in place of the temperature labels | `4153f42d`, `5e53a0de`, `61247e6f` |
| The light's city and channel are in Settings, and its sliders are on the Lighting card | `c967b683` |
| The menu bar panel's window leaves room for the glass's shadow, which had shown only in its corners | `5e2fbbf2`, `e667632f` |
| Clicking the icon closes the menu bar panel again; three always-true macOS 27 checks went; the panel's opening is timed in the log | `fd737c52` |
| The panels float over the stage below 920 pt, up from 860, and the camera's picture is dimmed under them. This settles both of the owner's decisions above | `c0e5d494` |
| MXBar logs why the key light changes and whether it's watching the camera | `67f57959` |
| The tests keep their settings in memory; 4,861 leftover preference files were deleted | `985c6fa3` |

Left open when the owner asked to finalise, 23 Dec 2026:
- The menu bar panel and its controls are on screen about 0.2 s after it's asked for, measured from screen captures. What arrives later is the camera's picture, which has to wait for the camera to start. Closed later the same day: the picture now shows a blurred loading picture the owner takes once from Settings, until the live one arrives (first built as the last frame of each run, `372f3127`; switching the frame tap on only at close was tried and took 0.72 s with no frame after it); closing no longer waits 0.4 s for the camera (`c49e7d66`); and the first panel after launch opens in place instead of sliding in from the icon's corner (`4a23933e`).
- The panels floating over the stage in a narrow window, and the dimming under them, weren't looked at: the owner doesn't use the window that narrow.
- A Debug build keeps its own settings (`com.bwarren85.mxbar.debug`) and macOS can launch it in place of the installed app. Delete its app bundle from Xcode's build folder after using one.
