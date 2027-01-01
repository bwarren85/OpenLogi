import Testing

/// Replies from the agent arriving after the profile shown has changed:
/// delivered here in chosen orders, as a fast hand on the Editing menu makes
/// them.
struct ButtonsStateTests {
    private static let safari = "com.apple.Safari"
    private static let mail = "com.apple.mail"

    /// `mark` tells one copy of a profile's buttons from another.
    private func panel(_ app: String?, _ mark: String = "") -> BindingsPanel {
        let back = ButtonFixture.control(.back, .single(action: ButtonFixture.action("Back \(mark)")))
        return BindingsPanel(mouse: .master, app: app, controls: [back], apps: [Self.safari])
    }

    /// A state showing `app`, its buttons read.
    private func showing(_ app: String?, _ mark: String = "") -> ButtonsState {
        var state = ButtonsState()
        _ = state.show(app: app)
        _ = state.finish(state.begin(isWrite: false), .panel(panel(app, mark)))
        return state
    }

    @Test func aReadShowsItsProfile() {
        let state = showing(nil)
        #expect(state.shownPanel == panel(nil))
        #expect(!state.isWorking)
        #expect(state.problem.message == nil)
    }

    @Test func choosingTheProfileShownReadsNothing() {
        var state = showing(Self.safari)
        let needsRead = state.show(app: Self.safari)
        #expect(!needsRead)
        #expect(state.shownPanel != nil)
    }

    @Test func anotherProfilesButtonsDontShowUnderTheNewName() {
        var state = showing(Self.safari)
        let needsRead = state.show(app: Self.mail)
        #expect(needsRead)
        #expect(state.shownPanel == nil)
        // Still there for the menu's list of apps.
        #expect(state.panel?.apps == [Self.safari])
    }

    /// The defect: Safari, Mail, Safari again showed Safari's old buttons at
    /// once, before the new read answered.
    @Test func goingAwayAndBackShowsNothingUntilTheNewReadAnswers() {
        var state = showing(Self.safari, "old")
        _ = state.show(app: Self.mail)
        let mail = state.begin(isWrite: false)
        _ = state.show(app: Self.safari)
        let safari = state.begin(isWrite: false)
        #expect(state.shownPanel == nil)
        _ = state.finish(mail, .panel(panel(Self.mail)))
        #expect(state.shownPanel == nil)
        _ = state.finish(safari, .panel(panel(Self.safari, "new")))
        #expect(state.shownPanel == panel(Self.safari, "new"))
    }

    /// A change to Safari's buttons answers while Mail is shown, then Safari
    /// is chosen again: the answer is neither Mail's nor the Safari to come.
    @Test func aLateAnswerToAChangeNeverShows() {
        var state = showing(Self.safari, "before the change")
        let write = state.begin(isWrite: true)
        _ = state.show(app: Self.mail)
        let mail = state.begin(isWrite: false)
        _ = state.finish(write, .panel(panel(Self.safari, "changed")))
        #expect(state.shownPanel == nil)
        _ = state.show(app: Self.safari)
        #expect(state.shownPanel == nil)
        _ = state.finish(mail, .panel(panel(Self.mail)))
        #expect(state.shownPanel == nil)
    }

    /// With the old copy on show, a failed read left it there, editable, and
    /// with no Try Again.
    @Test func theNewReadFailingLeavesNothingToEdit() {
        var state = showing(Self.safari, "old")
        _ = state.show(app: Self.mail)
        _ = state.show(app: Self.safari)
        let read = state.begin(isWrite: false)
        let needsRead = state.finish(read, .failed("The agent didn't answer."))
        #expect(!needsRead)
        #expect(state.shownPanel == nil)
        #expect(!state.isWorking)
        #expect(state.problem.message == "The agent didn't answer.")
    }

    @Test func aFailedReadForAProfileNoLongerShownSaysNothing() {
        var state = showing(Self.safari)
        _ = state.show(app: Self.mail)
        let mail = state.begin(isWrite: false)
        _ = state.show(app: Self.safari)
        let safari = state.begin(isWrite: false)
        _ = state.finish(mail, .failed("Couldn't read Mail."))
        #expect(state.problem.message == nil)
        _ = state.finish(safari, .panel(panel(Self.safari)))
        #expect(state.problem.message == nil)
        #expect(state.shownPanel != nil)
    }

    @Test func aSuccessfulReadForAProfileNoLongerShownClearsNothing() {
        var state = showing(Self.safari)
        _ = state.finish(state.begin(isWrite: false), .failed("Couldn't read Safari."))
        _ = state.show(app: Self.mail)
        let mail = state.begin(isWrite: false)
        _ = state.show(app: Self.safari)
        let safari = state.begin(isWrite: false)
        // Asked at once: Safari's own answer could put the problem back.
        _ = state.finish(mail, .panel(panel(Self.mail)))
        #expect(state.problem.message == "Couldn't read Safari.")
        #expect(state.shownPanel == nil)
        _ = state.finish(safari, .panel(panel(Self.safari)))
        #expect(state.problem.message == nil)
    }

    /// A change that didn't save is worth knowing whatever is shown by now.
    @Test func aFailedChangeStillShowsAfterTheProfileChanges() {
        var state = showing(Self.safari)
        let write = state.begin(isWrite: true)
        _ = state.show(app: Self.mail)
        let mail = state.begin(isWrite: false)
        let needsRead = state.finish(write, .failed("Couldn't save."))
        #expect(!needsRead)
        #expect(state.problem.message == "Couldn't save.")
        // The read that follows mustn't hide why the change failed.
        _ = state.finish(mail, .panel(panel(Self.mail)))
        #expect(state.problem.message == "Couldn't save.")
        #expect(state.shownPanel == panel(Self.mail))
    }

    @Test func aFailedChangeWithNothingElseOutAsksForARead() {
        var state = showing(nil)
        let needsRead = state.finish(state.begin(isWrite: true), .failed("Couldn't save."))
        #expect(needsRead)
        // One already on its way will do.
        let write = state.begin(isWrite: true)
        let read = state.begin(isWrite: false)
        let needsAnotherRead = state.finish(write, .failed("Couldn't save."))
        #expect(!needsAnotherRead)
        _ = state.finish(read, .panel(panel(nil)))
    }

    @Test func aSavedChangeClearsTheProblemEvenUnderAnotherProfile() {
        var state = showing(Self.safari)
        _ = state.finish(state.begin(isWrite: true), .failed("Couldn't save."))
        let retry = state.begin(isWrite: true)
        _ = state.show(app: nil)
        _ = state.finish(retry, .panel(panel(Self.safari)))
        #expect(state.problem.message == nil)
        #expect(state.shownPanel == nil)
    }

    @Test func aChangeShowsItsResultUnderItsOwnProfile() {
        var state = showing(Self.safari, "old")
        _ = state.finish(state.begin(isWrite: true), .panel(panel(Self.safari, "changed")))
        #expect(state.shownPanel == panel(Self.safari, "changed"))
    }

    /// Removing the app shown goes back to all apps; the call answers with
    /// their buttons.
    @Test func removingTheOpenAppShowsAllApps() {
        var state = showing(Self.safari)
        let pending = state.begin(isWrite: false)
        let needsRead = state.show(app: nil)
        #expect(needsRead)
        let remove = state.begin(isWrite: true)
        _ = state.finish(pending, .panel(panel(Self.safari)))
        #expect(state.shownPanel == nil)
        _ = state.finish(remove, .panel(panel(nil)))
        #expect(state.shownPanel == panel(nil))
    }

    @Test func anAppWithNothingSavedShowsOnceItsRead() {
        var state = showing(nil)
        _ = state.show(app: Self.mail)
        #expect(state.shownPanel == nil)
        _ = state.finish(state.begin(isWrite: false), .panel(panel(Self.mail)))
        #expect(state.shownPanel == panel(Self.mail))
    }

    @Test func theMouseGoingTakesItsButtonsAndItsPendingAnswers() {
        var state = showing(nil, "old")
        let read = state.begin(isWrite: false)
        state.mouseGone()
        #expect(state.shownPanel == nil)
        #expect(state.panel == nil)
        _ = state.finish(read, .panel(panel(nil, "from before")))
        #expect(state.shownPanel == nil)
        // It comes back and is read again.
        _ = state.finish(state.begin(isWrite: false), .panel(panel(nil, "new")))
        #expect(state.shownPanel == panel(nil, "new"))
    }

    /// Not what the agent does, but nothing here should depend on that.
    @Test func anAnswerForTheWrongAppIsNotShown() {
        var state = showing(nil)
        _ = state.show(app: Self.safari)
        _ = state.finish(state.begin(isWrite: false), .panel(panel(Self.mail)))
        #expect(state.shownPanel == nil)
    }

    @Test func itsBusyUntilEveryCallHasAnsweredWhateverWasDoneWithTheAnswer() {
        var state = showing(nil)
        let first = state.begin(isWrite: false)
        _ = state.show(app: Self.safari)
        let second = state.begin(isWrite: false)
        _ = state.finish(first, .panel(panel(nil)))
        #expect(state.isWorking)
        _ = state.finish(second, .failed("No"))
        #expect(!state.isWorking)
    }

    @Test func aRefusalShowsAsAFailedChange() {
        var state = showing(nil)
        state.refuse("That app has no bundle identifier.")
        #expect(state.problem.message == "That app has no bundle identifier.")
        state.dismissProblem()
        #expect(state.problem.message == nil)
    }
}
