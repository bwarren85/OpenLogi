import Testing

/// The camera leaves and comes back on the KVM while calls to it are still
/// out: what an answer from the connection before may do (nothing).
struct CameraSettingsStateTests {
    private func panel(_ active: String) -> CameraPanel {
        CameraPanel(controls: [], autos: [], fov: nil, profiles: [Profile(id: active, builtin: false)],
                    activeProfile: active, previewMode: nil, slowLink: nil)
    }

    /// A state with a camera connected, as the agent's first report leaves it.
    private func connected(panel: CameraPanel? = nil) -> CameraSettingsState {
        var state = CameraSettingsState(panel: panel)
        _ = state.seen("brio-1")
        if let panel { _ = state.finish(state.begin(), .panel(panel)) }
        return state
    }

    /// The agent reports the camera on every scan; only a change is news.
    @Test func theSameCameraAgainChangesNothing() {
        var state = connected(panel: panel("Desk"))
        let read = state.begin()
        let changed = state.seen("brio-1")
        #expect(!changed)
        #expect(state.panel == panel("Desk"))
        #expect(state.finish(read, .panel(panel("Now"))) == panel("Now"))
    }

    /// Moved to another port between two scans: reported under a new id and
    /// never as gone. Still a new connection.
    @Test func anotherCameraWithNoGapIsANewConnection() {
        var state = connected(panel: panel("Desk"))
        let old = state.begin()
        let changed = state.seen("brio-2")
        #expect(changed)
        #expect(state.panel == nil)
        let new = state.begin()
        #expect(state.finish(old, .panel(panel("Before"))) == nil)
        _ = state.finish(new, .failed("Couldn't read the camera."))
        #expect(state.panel == nil)
        #expect(state.problem == "Couldn't read the camera.")
    }

    @Test func theCameraComingBackIsANewConnection() {
        var state = connected()
        let old = state.begin()
        _ = state.seen(nil)
        let back = state.seen("brio-1")
        #expect(back)
        #expect(state.finish(old, .panel(panel("Before"))) == nil)
        #expect(state.panel == nil)
    }

    @Test func aReadFillsThePanelAndAnnouncesIt() {
        var state = connected()
        let read = state.begin()
        #expect(state.isWorking)
        #expect(state.finish(read, .panel(panel("Desk"))) == panel("Desk"))
        #expect(state.panel == panel("Desk"))
        #expect(!state.isWorking)
    }

    @Test func aFailureShowsAndKeepsThePanel() {
        var state = connected(panel: panel("Desk"))
        let write = state.begin()
        #expect(state.finish(write, .failed("No")) == nil)
        #expect(state.problem == "No")
        #expect(state.panel == panel("Desk"))
    }

    @Test func aSuccessClearsTheProblem() {
        var state = connected()
        _ = state.finish(state.begin(), .failed("No"))
        _ = state.finish(state.begin(), .panel(panel("Desk")))
        #expect(state.problem == nil)
    }

    /// The defect: a read in flight when the camera left put its panel back.
    @Test func aReadThatAnswersAfterTheCameraLeftChangesNothing() {
        var state = connected()
        let read = state.begin()
        _ = state.seen(nil)
        #expect(state.finish(read, .panel(panel("Desk"))) == nil)
        #expect(state.panel == nil)
        #expect(state.problem == nil)
        #expect(!state.isWorking)
    }

    @Test func aFailureFromTheConnectionBeforeIsNotShown() {
        var state = connected()
        let write = state.begin()
        _ = state.seen(nil)
        _ = state.finish(write, .failed("The MX Brio isn't connected."))
        #expect(state.problem == nil)
    }

    @Test func anOldAnswerArrivingBeforeTheNewReadDoesNotStandInForIt() {
        var state = connected()
        let old = state.begin()
        _ = state.seen(nil)
        _ = state.seen("brio-1")
        let new = state.begin()
        #expect(state.finish(old, .panel(panel("Before"))) == nil)
        #expect(state.panel == nil)
        // Still reading: the new connection's own answer is owed.
        #expect(state.isWorking)
        #expect(state.finish(new, .panel(panel("Now"))) == panel("Now"))
        #expect(state.panel == panel("Now"))
    }

    @Test func anOldAnswerArrivingAfterTheNewReadDoesNotReplaceIt() {
        var state = connected()
        let old = state.begin()
        _ = state.seen(nil)
        _ = state.seen("brio-1")
        let new = state.begin()
        _ = state.finish(new, .panel(panel("Now")))
        #expect(state.finish(old, .panel(panel("Before"))) == nil)
        #expect(state.panel == panel("Now"))
        #expect(!state.isWorking)
    }

    /// The case that showed the last connection's values as current.
    @Test func theNewReadFailingLeavesNoPanelFromBefore() {
        var state = connected()
        let old = state.begin()
        _ = state.seen(nil)
        _ = state.seen("brio-1")
        let new = state.begin()
        _ = state.finish(old, .panel(panel("Before")))
        _ = state.finish(new, .failed("Couldn't read the camera."))
        #expect(state.panel == nil)
        #expect(state.problem == "Couldn't read the camera.")
    }

    @Test func switchingAwayAndBackTwiceOnlyTheLastConnectionCounts() {
        var state = connected()
        let first = state.begin()
        _ = state.seen(nil)
        _ = state.seen("brio-1")
        let second = state.begin()
        _ = state.seen(nil)
        _ = state.seen("brio-1")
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
        var state = connected()
        let before = state.ticket
        state.failed(before, "Shown")
        #expect(state.problem == "Shown")
        _ = state.seen(nil)
        state.failed(before, "Late")
        #expect(state.problem == nil)
    }

    @Test func dismissingClearsOnlyTheProblem() {
        var state = connected(panel: panel("Desk"))
        _ = state.finish(state.begin(), .failed("No"))
        state.dismissProblem()
        #expect(state.problem == nil)
        #expect(state.panel == panel("Desk"))
    }
}
