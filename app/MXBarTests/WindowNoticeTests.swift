import Testing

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
