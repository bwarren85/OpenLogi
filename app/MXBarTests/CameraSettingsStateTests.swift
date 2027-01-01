import Testing

/// The camera leaves and comes back on the KVM while calls to it are still
/// out: what an answer from the connection before may do (nothing).
struct CameraSettingsStateTests {
    private func panel(_ active: String) -> CameraPanel {
        CameraPanel(controls: [], autos: [], fov: nil, profiles: [Profile(id: active, builtin: false)],
                    activeProfile: active, previewMode: nil, slowLink: nil)
    }

    @Test func aReadFillsThePanelAndAnnouncesIt() {
        var state = CameraSettingsState()
        let read = state.begin()
        #expect(state.isWorking)
        #expect(state.finish(read, .panel(panel("Desk"))) == panel("Desk"))
        #expect(state.panel == panel("Desk"))
        #expect(!state.isWorking)
    }

    @Test func aFailureShowsAndKeepsThePanel() {
        var state = CameraSettingsState(panel: panel("Desk"))
        let write = state.begin()
        #expect(state.finish(write, .failed("No")) == nil)
        #expect(state.problem == "No")
        #expect(state.panel == panel("Desk"))
    }

    @Test func aSuccessClearsTheProblem() {
        var state = CameraSettingsState()
        _ = state.finish(state.begin(), .failed("No"))
        _ = state.finish(state.begin(), .panel(panel("Desk")))
        #expect(state.problem == nil)
    }

    /// The defect: a read in flight when the camera left put its panel back.
    @Test func aReadThatAnswersAfterTheCameraLeftChangesNothing() {
        var state = CameraSettingsState()
        let read = state.begin()
        state.clear()
        #expect(state.finish(read, .panel(panel("Desk"))) == nil)
        #expect(state.panel == nil)
        #expect(state.problem == nil)
        #expect(!state.isWorking)
    }

    @Test func aFailureFromTheConnectionBeforeIsNotShown() {
        var state = CameraSettingsState()
        let write = state.begin()
        state.clear()
        _ = state.finish(write, .failed("The MX Brio isn't connected."))
        #expect(state.problem == nil)
    }

    @Test func anOldAnswerArrivingBeforeTheNewReadDoesNotStandInForIt() {
        var state = CameraSettingsState()
        let old = state.begin()
        state.clear()
        let new = state.begin()
        #expect(state.finish(old, .panel(panel("Before"))) == nil)
        #expect(state.panel == nil)
        // Still reading: the new connection's own answer is owed.
        #expect(state.isWorking)
        #expect(state.finish(new, .panel(panel("Now"))) == panel("Now"))
        #expect(state.panel == panel("Now"))
    }

    @Test func anOldAnswerArrivingAfterTheNewReadDoesNotReplaceIt() {
        var state = CameraSettingsState()
        let old = state.begin()
        state.clear()
        let new = state.begin()
        _ = state.finish(new, .panel(panel("Now")))
        #expect(state.finish(old, .panel(panel("Before"))) == nil)
        #expect(state.panel == panel("Now"))
        #expect(!state.isWorking)
    }

    /// The case that showed the last connection's values as current.
    @Test func theNewReadFailingLeavesNoPanelFromBefore() {
        var state = CameraSettingsState()
        let old = state.begin()
        state.clear()
        let new = state.begin()
        _ = state.finish(old, .panel(panel("Before")))
        _ = state.finish(new, .failed("Couldn't read the camera."))
        #expect(state.panel == nil)
        #expect(state.problem == "Couldn't read the camera.")
    }

    @Test func switchingAwayAndBackTwiceOnlyTheLastConnectionCounts() {
        var state = CameraSettingsState()
        let first = state.begin()
        state.clear()
        let second = state.begin()
        state.clear()
        let third = state.begin()
        _ = state.finish(second, .panel(panel("Second")))
        _ = state.finish(first, .failed("No"))
        #expect(state.panel == nil)
        #expect(state.problem == nil)
        _ = state.finish(third, .panel(panel("Third")))
        #expect(state.panel == panel("Third"))
        #expect(!state.isWorking)
    }

    @Test func aFailureToSaveThePreviewModeFromBeforeIsNotShown() {
        var state = CameraSettingsState()
        let before = state.ticket
        state.failed(before, "Shown")
        #expect(state.problem == "Shown")
        state.clear()
        state.failed(before, "Late")
        #expect(state.problem == nil)
    }

    @Test func dismissingClearsOnlyTheProblem() {
        var state = CameraSettingsState(panel: panel("Desk"))
        _ = state.finish(state.begin(), .failed("No"))
        state.dismissProblem()
        #expect(state.problem == nil)
        #expect(state.panel == panel("Desk"))
    }
}
