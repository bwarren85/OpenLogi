import Foundation
import Testing

struct AgentRestartTests {
    private var policy = AgentRestartPolicy()
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private mutating func ask(_ state: ConnectionState = .agentNotRunning, at seconds: TimeInterval,
                              registered: Bool = true) -> Bool {
        policy.shouldRestart(state: state, registered: registered, now: start + seconds)
    }

    @Test mutating func waits_before_restarting() {
        #expect(!ask(at: 0))
        #expect(!ask(at: 4))
        #expect(ask(at: 5))
    }

    @Test mutating func does_not_restart_an_unregistered_agent() {
        #expect(!ask(at: 0, registered: false))
        #expect(!ask(at: 5, registered: false))
        #expect(!ask(at: 60, registered: false))
    }

    @Test mutating func spaces_attempts() {
        #expect(!ask(at: 0))
        #expect(ask(at: 5))
        #expect(!ask(at: 20))
        #expect(ask(at: 35))
    }

    @Test mutating func a_connection_resets_the_wait() {
        #expect(!ask(at: 0))
        #expect(!ask(.connected, at: 3))
        #expect(!ask(at: 4))
        #expect(!ask(at: 8))
        #expect(ask(at: 9))
    }

    /// The bridge reports `.connecting` before every retry, so it must not
    /// count as the agent being back.
    @Test mutating func a_retry_does_not_reset_the_wait() {
        #expect(!ask(at: 0))
        #expect(!ask(.connecting, at: 4))
        #expect(!ask(at: 4))
        #expect(!ask(.connecting, at: 6))
        #expect(ask(at: 6))
    }
}
