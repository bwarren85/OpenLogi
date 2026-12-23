import Testing

struct WindowNoticeTests {
    @Test func nothingWrongIsNoNotice() {
        #expect(WindowNotice.list(agentRecovery: nil, agentSetupProblem: nil, permission: nil,
                                  needsLoginApproval: false, refusedChanges: [], mouseIsAsleep: false).isEmpty)
    }

    @Test func appWideProblemsComeBeforeTheDevices() {
        let permission = AgentPermissions(inputMonitoring: false, accessibility: true, deviceBlocked: false).notice
        let list = WindowNotice.list(agentRecovery: ("Emmex Agent isn’t running", "Start it."), agentSetupProblem: "No.",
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

    /// Or an open list would redraw every row when the first problem clears.
    @Test func aNoticeStaysTheSameWhenAnEarlierOneClears() {
        func list(setupProblem: String?) -> [WindowNotice] {
            WindowNotice.list(agentRecovery: nil, agentSetupProblem: setupProblem, permission: nil,
                              needsLoginApproval: true, refusedChanges: ["x", "x"], mouseIsAsleep: true)
        }
        let before = list(setupProblem: "No.")
        #expect(Set(before.map(\.id)).count == before.count)
        #expect(list(setupProblem: nil) == Array(before.dropFirst()))
    }
}
