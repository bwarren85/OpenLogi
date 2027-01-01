import Testing

/// Controls and actions made up for the button map's tests.
enum ButtonFixture {
    static func action(_ label: String) -> ActionChoice {
        ActionChoice(id: label.lowercased(), label: label, category: "Test")
    }

    static func control(_ control: MouseControl, _ binding: ControlBinding, own: String? = nil,
                        ownDown: String? = nil) -> ControlState {
        ControlState(control: control, binding: binding, appOverride: own.map(action),
                     appOverrideDown: ownDown.map(action), canHold: true, canGesture: false, isDefault: true,
                     thumbWheelReversed: nil)
    }
}

/// An app's name on the menu above the map.
struct EditingNameTests {
    @Test func anOrdinaryNameIsLeftAlone() {
        #expect(EditingName.short("Safari") == "Safari")
        #expect(EditingName.short(String(repeating: "a", count: 28)).count == 28)
    }

    @Test func aLongNameIsCutWithAnEllipsis() {
        let short = EditingName.short("Standing Desk Reminder and Posture Coach Professional")
        #expect(short == "Standing Desk Reminder and…")
        #expect(short.count <= EditingName.longest)
    }
}

/// Whose buttons are on show.
struct BindingsPanelScopeTests {
    private func panel(app: String?) -> BindingsPanel {
        BindingsPanel(mouse: .master, app: app, controls: [], apps: ["com.apple.Safari"])
    }

    @Test func buttonsShowUnderTheirOwnProfile() {
        #expect(panel(app: nil).showing(nil) != nil)
        #expect(panel(app: "com.apple.Safari").showing("com.apple.Safari") != nil)
    }

    /// Between choosing a profile and its buttons arriving.
    @Test func buttonsNeverShowUnderAnotherProfilesName() {
        #expect(panel(app: nil).showing("com.apple.Safari") == nil)
        #expect(panel(app: "com.apple.Safari").showing(nil) == nil)
        #expect(panel(app: "com.apple.Safari").showing("com.apple.Mail") == nil)
    }
}

/// What a callout says a button does (`docs/plans/phase-13.md`).
struct ControlSummaryTests {
    private func action(_ label: String) -> ActionChoice { ButtonFixture.action(label) }

    private func control(_ control: MouseControl, _ binding: ControlBinding, own: String? = nil,
                         ownDown: String? = nil) -> ControlState {
        ButtonFixture.control(control, binding, own: own, ownDown: ownDown)
    }

    @Test func oneActionIsOnePlainPart() {
        let summary = ControlSummary(control(.back, .single(action: action("Back"))), inApp: false)
        #expect(summary.parts == [.plain("Back")])
        #expect(!summary.hasDirections)
        #expect(!summary.isAppsOwn)
        #expect(summary.spoken == "Back")
    }

    @Test func aHoldIsNamedAfterThePress() {
        let binding = ControlBinding.tapAndHold(tap: action("Back"), hold: action("Mission Control"))
        #expect(ControlSummary(control(.back, binding), inApp: false).parts
            == [.plain("Back"), .plain("Hold: Mission Control")])
    }

    @Test func swipesAreListedInOneOrderWhateverOrderTheyArriveIn() {
        let binding = ControlBinding.gesture(directions: [
            DirectionAction(direction: .left, action: action("Previous")),
            DirectionAction(direction: .click, action: action("Mission Control")),
            DirectionAction(direction: .up, action: action("Desktop")),
        ])
        let summary = ControlSummary(control(.gestureButton, binding), inApp: false)
        #expect(summary.parts.map(\.text) == ["Mission Control", "Desktop", "Previous"])
        #expect(summary.hasDirections)
        #expect(summary.spoken == "Press: Mission Control, Swipe up: Desktop, Swipe left: Previous")
    }

    @Test func theThumbWheelHasAPartForEachWay() {
        let binding = ControlBinding.thumbWheel(up: action("Scroll Right"), down: action("Scroll Left"))
        #expect(ControlSummary(control(.thumbWheel, binding), inApp: false).parts
            == [.up("Scroll Right"), .down("Scroll Left")])
    }

    /// In an app's profile, a button the app doesn't change says what all
    /// apps do.
    @Test func anAppThatChangesNothingShowsAllApps() {
        let binding = ControlBinding.tapAndHold(tap: action("Back"), hold: action("Mission Control"))
        let summary = ControlSummary(control(.back, binding), inApp: true)
        #expect(summary.parts == [.plain("Back"), .plain("Hold: Mission Control")])
        #expect(!summary.isAppsOwn)
    }

    @Test func anAppsOwnActionTakesThePlaceOfAllApps() {
        let summary = ControlSummary(control(.back, .single(action: action("Back")), own: "New Tab"), inApp: true)
        #expect(summary.parts == [.plain("New Tab")])
        #expect(summary.isAppsOwn)
    }

    /// The bridge only sends overrides for the app shown, but the scope is
    /// the one asked about.
    @Test func anOverrideDoesNotShowInAllApps() {
        let summary = ControlSummary(control(.back, .single(action: action("Back")), own: "New Tab"), inApp: false)
        #expect(summary.parts == [.plain("Back")])
        #expect(!summary.isAppsOwn)
    }

    /// What the bridge sends for an app with a wheel of its own: both turns,
    /// the one the user didn't choose filled in from All Apps when it was
    /// saved.
    @Test func anAppsOwnWheelShowsBothItsTurns() {
        let binding = ControlBinding.thumbWheel(up: action("Scroll Right"), down: action("Scroll Left"))
        let summary = ControlSummary(control(.thumbWheel, binding, own: "Scroll Right", ownDown: "Zoom Out"),
                                     inApp: true)
        #expect(summary.parts == [.up("Scroll Right"), .down("Zoom Out")])
        #expect(summary.isAppsOwn)
    }

    @Test func aWheelTheAppLeavesAloneShowsAllApps() {
        let binding = ControlBinding.thumbWheel(up: action("Scroll Right"), down: action("Scroll Left"))
        let summary = ControlSummary(control(.thumbWheel, binding), inApp: true)
        #expect(summary.parts == [.up("Scroll Right"), .down("Scroll Left")])
        #expect(!summary.isAppsOwn)
    }

    /// Defensive, and not a state the bridge returns: it fills a missing turn from All Apps
    /// when it reads, and saves both. If one ever arrived alone, the label
    /// says what that turn does, not that it follows.
    @Test func aHalfSetWheelTheBridgeNeverSendsIsStillReadSensibly() {
        let binding = ControlBinding.thumbWheel(up: action("Scroll Right"), down: action("Scroll Left"))
        let summary = ControlSummary(control(.thumbWheel, binding, ownDown: "Zoom Out"), inApp: true)
        #expect(summary.parts == [.up("Scroll Right"), .down("Zoom Out")])
        #expect(summary.isAppsOwn)
        #expect(ControlSummary.followingAllApps(control(.thumbWheel, binding, ownDown: "Zoom Out")).isEmpty)
    }
}

/// What an app's profile leaves as it is in all apps, said in the editor.
struct FollowingAllAppsTests {
    private func action(_ label: String) -> ActionChoice { ButtonFixture.action(label) }

    @Test func aPressTheAppHasNotSetFollowsAllApps() {
        let state = ButtonFixture.control(.back, .single(action: action("Back")))
        #expect(ControlSummary.followingAllApps(state) == [.plain("Press: Back")])
    }

    @Test func aPressTheAppSetsLeavesNothingToFollow() {
        let state = ButtonFixture.control(.back, .single(action: action("Back")), own: "New Tab")
        #expect(ControlSummary.followingAllApps(state).isEmpty)
    }

    /// The agent replaces the whole button with the app's press, so its
    /// hold goes too.
    @Test func anAppsOwnPressLeavesNoHoldToFollow() {
        let binding = ControlBinding.tapAndHold(tap: action("Back"), hold: action("Mission Control"))
        #expect(ControlSummary.followingAllApps(ButtonFixture.control(.back, binding, own: "New Tab")).isEmpty)
        #expect(ControlSummary.followingAllApps(ButtonFixture.control(.back, binding))
            == [.plain("Press: Back"), .plain("Hold: Mission Control")])
    }

    @Test func anAppsOwnPressLeavesNoSwipesToFollow() {
        let binding = ControlBinding.gesture(directions: [
            DirectionAction(direction: .click, action: action("Mission Control")),
            DirectionAction(direction: .up, action: action("Desktop")),
        ])
        #expect(ControlSummary.followingAllApps(ButtonFixture.control(.gestureButton, binding)).map(\.text)
            == ["Mission Control", "Desktop"])
        #expect(ControlSummary.followingAllApps(ButtonFixture.control(.gestureButton, binding, own: "Launchpad"))
            .isEmpty)
    }

    @Test func anAppsOwnPressLeavesNoHoldToScroll() {
        let binding = ControlBinding.wheelHold(click: action("Back"))
        #expect(ControlSummary.followingAllApps(ButtonFixture.control(.back, binding, own: "New Tab")).isEmpty)
        #expect(ControlSummary.followingAllApps(ButtonFixture.control(.back, binding))
            == [.plain("Press: Back"), .plain("Hold to scroll sideways")])
    }

    @Test func theEditorWarnsWhatAPressOfItsOwnWouldCost() {
        let hold = ButtonFixture.control(.back, .tapAndHold(tap: action("Back"), hold: action("Mission Control")))
        #expect(hold.overrideNote(app: "Safari")
            == "A press chosen here replaces the whole button in Safari: its hold won’t work there.")
        let swipes = ButtonFixture.control(.gestureButton, .gesture(directions: []))
        #expect(swipes.overrideNote(app: "Safari")
            == "A press chosen here replaces the whole button in Safari: its swipes won’t work there.")
    }

    @Test func theEditorSaysWhatAPressOfItsOwnHasCost() {
        let state = ButtonFixture.control(.back, .wheelHold(click: action("Back")), own: "New Tab")
        #expect(state.overrideNote(app: "Safari") == "In Safari this button only does the press above. "
            + "Its hold to scroll sideways from All Apps won’t work there.")
    }

    @Test func aButtonWithOnlyAPressHasNothingToLose() {
        #expect(ButtonFixture.control(.middle, .single(action: action("Middle Click"))).overrideNote(app: "Safari")
            == nil)
    }

    /// An app's wheel is saved as a pair: both turns follow All Apps, or
    /// neither does.
    @Test func bothTurnsOfTheThumbWheelFollowAllAppsUntilTheAppHasItsOwnWheel() {
        let binding = ControlBinding.thumbWheel(up: action("Scroll Right"), down: action("Scroll Left"))
        #expect(ControlSummary.followingAllApps(ButtonFixture.control(.thumbWheel, binding))
            == [.up("Scroll Right"), .down("Scroll Left")])
        // One turn chosen: the bridge saved the other as it was that day.
        #expect(ControlSummary.followingAllApps(ButtonFixture.control(.thumbWheel, binding, own: "Scroll Right",
                                                                      ownDown: "Zoom Out")).isEmpty)
    }

    @Test func theEditorSaysThatOneTurnOfItsOwnFixesBoth() {
        let binding = ControlBinding.thumbWheel(up: action("Scroll Right"), down: action("Scroll Left"))
        #expect(ButtonFixture.control(.thumbWheel, binding).overrideNote(app: "Safari")
            == "A turn chosen here gives Safari its own wheel: both turns are saved for it.")
        #expect(ButtonFixture.control(.thumbWheel, binding, own: "Scroll Right", ownDown: "Zoom Out")
            .overrideNote(app: "Safari") == "Safari has its own wheel. Its turns no longer follow All Apps.")
    }

    @Test func theEditorIsTitledWithTheAppItChanges() {
        #expect(MouseControl.back.editorTitle(app: nil) == "Back")
        #expect(MouseControl.back.editorTitle(app: "Safari") == "Back · Safari")
    }
}

/// The line under the map.
struct ButtonsHintTests {
    private func panel(app: String?, own: String? = nil) -> BindingsPanel {
        let back = ButtonFixture.control(.back, .single(action: ButtonFixture.action("Back")), own: own)
        return BindingsPanel(mouse: .master, app: app, controls: [back], apps: [])
    }

    @Test func allAppsSaysHowToChangeAButton() {
        #expect(panel(app: nil).hint(app: nil, hasPicture: true)
            == "Click a button on the mouse, or its label, to change what it does.")
    }

    /// Without its render there's no mouse to click.
    @Test func withoutAPictureItDoesNotMentionTheMouse() {
        #expect(panel(app: nil).hint(app: nil, hasPicture: false) == "Click a button to change what it does.")
    }

    @Test func anAppWithButtonsOfItsOwnSaysHowTheyAreMarked() {
        #expect(panel(app: "com.apple.Safari", own: "New Tab").hint(app: "Safari", hasPicture: true)
            == "Buttons marked “Safari only” have their own setting in Safari.")
    }

    /// Safari given the action All Apps already has: still Safari's own, and
    /// marked, and the line doesn't claim a difference there isn't.
    @Test func anOverrideTheSameAsAllAppsIsStillTheAppsOwn() {
        let panel = panel(app: "com.apple.Safari", own: "Back")
        let summary = ControlSummary(panel.controls[0], inApp: true)
        #expect(summary.isAppsOwn)
        #expect(summary.parts == [.plain("Back")])
        #expect(!panel.hint(app: "Safari", hasPicture: true).contains("differ"))
    }

    /// The case where the press is the same and the button still isn't: the
    /// app's press is all that's left of it, and the editor says so.
    @Test func anAppsPressOnAButtonWithAHoldShowsOnlyThePress() {
        let binding = ControlBinding.tapAndHold(tap: ButtonFixture.action("Back"),
                                                hold: ButtonFixture.action("Mission Control"))
        let state = ButtonFixture.control(.back, binding, own: "Back")
        let summary = ControlSummary(state, inApp: true)
        #expect(summary.parts == [.plain("Back")])
        #expect(summary.isAppsOwn)
        #expect(state.overrideNote(app: "Safari")?.contains("only does the press") == true)
    }

    /// Nothing is marked, so the line doesn't point at marks.
    @Test func anAppWithNoneOfItsOwnSaysSo() {
        #expect(panel(app: "com.apple.mail").hint(app: "Mail", hasPicture: true)
            == "Every button does what it does in All Apps. Click one to change it for Mail.")
    }
}
