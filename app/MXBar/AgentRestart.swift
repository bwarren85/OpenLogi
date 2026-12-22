import Foundation
import os

/// Decides when to ask launchd to start MXBar Agent again.
struct AgentRestartPolicy {
    /// How long the agent must have been unreachable.
    static let patience: TimeInterval = 5
    /// The shortest time between two attempts.
    static let spacing: TimeInterval = 30

    private var unreachableSince: Date?
    private var lastAttempt: Date?

    /// Feed every connection state with the time it arrived. Returns true
    /// when a restart should be attempted now.
    mutating func shouldRestart(state: ConnectionState, registered: Bool, now: Date) -> Bool {
        switch state {
        // The bridge reports this before every retry; it says nothing yet
        // about whether the agent is back.
        case .connecting:
            return false
        case .agentNotRunning:
            break
        case .connected, .agentOutdated, .appOutdated, .failed:
            unreachableSince = nil
            return false
        }
        let since = unreachableSince ?? now
        unreachableSince = since
        guard registered,
              now.timeIntervalSince(since) >= Self.patience,
              lastAttempt.map({ now.timeIntervalSince($0) >= Self.spacing }) ?? true
        else { return false }
        lastAttempt = now
        return true
    }
}

/// Starts MXBar Agent again when it stays unreachable. After an Input
/// Monitoring grant the agent relaunches itself outside launchd, so nothing
/// else starts it if that copy stops.
@MainActor
final class AgentRestart {
    private let loginItems: LoginItems
    private var policy = AgentRestartPolicy()
    /// The last state that says whether the agent is there.
    private var state: ConnectionState = .connecting
    /// Asks again once the patience is up: the bridge may not report again
    /// for another 10 seconds.
    private var recheck: Task<Void, Never>?

    init(loginItems: LoginItems) {
        self.loginItems = loginItems
    }

    func connectionChanged(_ newState: ConnectionState) {
        guard newState != .connecting else { return }
        let wasRunning = state != .agentNotRunning
        state = newState
        ask()
        guard newState == .agentNotRunning else {
            recheck?.cancel()
            return
        }
        guard wasRunning else { return }
        recheck = Task { [weak self] in
            // A little over, so the wall clock has passed it too.
            try? await Task.sleep(for: .seconds(AgentRestartPolicy.patience + 0.1))
            guard !Task.isCancelled else { return }
            self?.ask()
        }
    }

    private func ask() {
        // Login Items can change without MXBar being activated.
        if state == .agentNotRunning { loginItems.refresh() }
        guard policy.shouldRestart(state: state, registered: loginItems.agentIsRegistered, now: Date())
        else { return }
        Self.kickstart()
    }

    /// Ask launchd to start the agent's job. Without `-k`, so a running job is
    /// never killed; a second copy of an agent that runs outside launchd loses
    /// its single-instance lock and exits.
    private static func kickstart() {
        let target = "gui/\(getuid())/\(LoginItems.agentLabel)"
        DispatchQueue.global(qos: .utility).async {
            let log = Logger(subsystem: "com.bwarren85.mxbar", category: "AgentRestart")
            let launchctl = Process()
            launchctl.executableURL = URL(filePath: "/bin/launchctl")
            launchctl.arguments = ["kickstart", target]
            do {
                try launchctl.run()
                launchctl.waitUntilExit()
                log.notice("kickstart \(target, privacy: .public): exit \(launchctl.terminationStatus)")
            } catch {
                log.error("Couldn't run launchctl: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
