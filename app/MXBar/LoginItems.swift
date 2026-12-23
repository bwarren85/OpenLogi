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
    /// The agent's launchd label.
    static let agentLabel = "com.bwarren85.mxbar.agent.service"
    /// The embedded agent's launchd plist, in `Contents/Library/LaunchAgents`.
    private static let agentPlist = "\(agentLabel).plist"

    /// Whether this copy of MXBar is the installed one.
    let isInstalled = Bundle.main.bundleURL.path.hasPrefix("/Applications/")

    private(set) var appStatus: SMAppService.Status = .notRegistered
    private(set) var agentStatus: SMAppService.Status = .notRegistered
    /// Why the last change to "Open MXBar at login" didn't take, in words for
    /// the Settings window.
    private(set) var problem: String?
    /// Why the agent couldn't be registered. Stays until a registration
    /// succeeds or macOS reports the agent enabled.
    private(set) var agentProblem: String?

    private let agent = SMAppService.agent(plistName: LoginItems.agentPlist)
    private static let setUpKey = "LoginItemsSetUp"
    private static let agentPlaceKey = "LoginItemsAgentPlace"
    /// This app's path and, from the agent's launchd plist, the agent's
    /// path inside it.
    private static var agentPlace: String {
        let plist = Bundle.main.bundleURL.appending(path: "Contents/Library/LaunchAgents/\(agentPlist)")
        let program = NSDictionary(contentsOf: plist)?["BundleProgram"] as? String ?? ""
        return Bundle.main.bundleURL.path + "/" + program
    }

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
        // What macOS registered includes where the agent sits. After the app
        // or its agent is renamed, the old registration still says enabled
        // but can't start anything, so it's dropped and made again.
        let place = Self.agentPlace
        let defaults = UserDefaults.standard
        if agent.status == .enabled, defaults.string(forKey: Self.agentPlaceKey) != place {
            try? agent.unregister()
        }
        if [.notRegistered, .notFound].contains(agent.status) {
            agentProblem = attempt { try agent.register() }
        }
        if agentProblem == nil { defaults.set(place, forKey: Self.agentPlaceKey) }
        if !UserDefaults.standard.bool(forKey: Self.setUpKey) {
            problem = attempt { try SMAppService.mainApp.register() }
            if problem == nil {
                UserDefaults.standard.set(true, forKey: Self.setUpKey)
            }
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
        problem = attempt {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        }
        refresh()
    }

    /// Whether launchd knows the agent and may start it. Never true for a
    /// build that isn't installed.
    var agentIsRegistered: Bool {
        isInstalled && agentStatus == .enabled
    }

    /// Whether the agent isn't allowed to run, so the mice keep their default
    /// buttons until the user allows it in Login Items.
    var agentNeedsApproval: Bool {
        isInstalled && agentStatus == .requiresApproval
    }

    /// `agentProblem`, unless the agent is only waiting for approval, which
    /// has a notice of its own.
    var agentSetupProblem: String? {
        agentNeedsApproval ? nil : agentProblem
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
        if agentStatus == .enabled { agentProblem = nil }
    }

    /// Run `change`. Returns why it failed, or `nil` if it succeeded.
    private func attempt(_ change: () throws -> Void) -> String? {
        do {
            try change()
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
