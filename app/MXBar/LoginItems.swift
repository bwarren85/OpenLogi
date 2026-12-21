import AppKit
import Observation
import ServiceManagement

/// MXBar's two login items: the agent, which runs whenever the user is
/// logged in, and MXBar itself, which opens at login when the user wants.
///
/// Only the copy installed in /Applications registers anything, so a build
/// run from Xcode never adds, removes or duplicates a login item.
@MainActor
@Observable
final class LoginItems {
    /// The embedded agent's launchd plist, in `Contents/Library/LaunchAgents`.
    static let agentPlist = "com.bwarren85.mxbar.agent.service.plist"

    /// Whether this copy of MXBar is the installed one.
    let isInstalled = Bundle.main.bundleURL.path.hasPrefix("/Applications/")

    private(set) var appStatus: SMAppService.Status = .notRegistered
    private(set) var agentStatus: SMAppService.Status = .notRegistered
    /// Why the last change didn't take, in words for the Settings window.
    private(set) var problem: String?

    private let agent = SMAppService.agent(plistName: LoginItems.agentPlist)
    private static let setUpKey = "LoginItemsSetUp"

    init() {
        refresh()
        // Approving an item in System Settings happens outside MXBar; look
        // again whenever the user comes back.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// Register the agent (always) and, the first time, MXBar itself.
    func setUp() {
        guard isInstalled else { return }
        if agent.status == .notRegistered || agent.status == .notFound {
            attempt { try agent.register() }
        }
        if !UserDefaults.standard.bool(forKey: Self.setUpKey) {
            UserDefaults.standard.set(true, forKey: Self.setUpKey)
            attempt { try SMAppService.mainApp.register() }
        }
        refresh()
    }

    /// Whether MXBar opens at login (including waiting for approval).
    var opensAtLogin: Bool {
        appStatus == .enabled || appStatus == .requiresApproval
    }

    func setOpensAtLogin(_ on: Bool) {
        guard isInstalled else { return }
        attempt {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        }
        refresh()
    }

    /// Whether macOS is waiting for the user to allow one of the items.
    var needsApproval: Bool {
        isInstalled && (agentStatus == .requiresApproval || appStatus == .requiresApproval)
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func refresh() {
        appStatus = SMAppService.mainApp.status
        agentStatus = agent.status
    }

    private func attempt(_ change: () throws -> Void) {
        do {
            try change()
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }
}
