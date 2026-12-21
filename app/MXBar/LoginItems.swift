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
    private static let agentPlist = "com.bwarren85.mxbar.agent.service.plist"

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
        if [.notRegistered, .notFound].contains(agent.status) {
            attempt { try agent.register() }
        }
        if !UserDefaults.standard.bool(forKey: Self.setUpKey),
           attempt({ try SMAppService.mainApp.register() }) {
            UserDefaults.standard.set(true, forKey: Self.setUpKey)
        }
        refresh()
    }

    /// Whether MXBar opens at login. (`requiresApproval` also means the user
    /// switched it off in Login Items, so it doesn't count.)
    var opensAtLogin: Bool {
        appStatus == .enabled
    }

    /// MXBar is registered to open at login but switched off (or not yet
    /// allowed) in Login Items.
    var appIsOffInLoginItems: Bool {
        isInstalled && appStatus == .requiresApproval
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

    /// Whether the agent isn't allowed to run, so the mice keep their default
    /// buttons until the user allows it in Login Items.
    var agentNeedsApproval: Bool {
        isInstalled && agentStatus == .requiresApproval
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// Read both statuses again. Called when MXBar's panel or Settings
    /// appears: an accessory app isn't always activated on the way back
    /// from System Settings.
    func refresh() {
        appStatus = SMAppService.mainApp.status
        agentStatus = agent.status
    }

    /// Run `change`, keeping its error for the Settings window. Returns
    /// whether it succeeded.
    @discardableResult
    private func attempt(_ change: () throws -> Void) -> Bool {
        do {
            try change()
            problem = nil
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }
}
