import AppKit
import Foundation
import Observation

/// What `AppScrollModel` needs from the mouse: `PointerModel` in the app, a
/// stand-in in the tests.
@MainActor
protocol ScrollDriver: AnyObject {
    /// The scroll settings as they are now.
    func normalScroll() async throws -> NormalScroll
    /// Put `app`'s settings into effect over `normal`, or go back to `normal`
    /// when `app` is empty. `PointerError.Asleep` means all but the wheel
    /// mode is done.
    func applyScroll(_ app: AppScroll, over normal: NormalScroll) async throws
    /// Go back to `normal` before returning, for quitting. Whether it worked.
    func restoreScrollNow(_ normal: NormalScroll) -> Bool
}

extension AppScroll {
    /// Changes nothing: every setting is the same as in all apps.
    static let none = AppScroll(speed: nil, smooth: nil, wheel: nil)
    var isEmpty: Bool { self == .none }
}

/// Scroll settings of their own for some apps, in effect while the app is in
/// front.
///
/// The settings in use before the first switch (`normal`) are saved until
/// they're back in effect, so they're also restored after a crash, or once a
/// mouse that was asleep or on the other computer returns.
@MainActor
@Observable
final class AppScrollModel {
    /// Each app's settings, by bundle id. Never holds an empty one.
    private(set) var profiles: [String: AppScroll]

    @ObservationIgnored private let driver: ScrollDriver
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let settleDelay: Duration
    @ObservationIgnored private let recheckDelay: Duration

    /// What to go back to; `nil` while the normal settings are in effect.
    @ObservationIgnored private(set) var normal: NormalScroll? {
        didSet { save(normal, Self.normalKey) }
    }
    @ObservationIgnored private var front: String?
    @ObservationIgnored private var isOnline = false
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var recheck: Task<Void, Never>?
    @ObservationIgnored private var switching: Task<Void, Never>?
    @ObservationIgnored private var isOutOfDate = false

    private static let profilesKey = "AppScrollProfiles"
    private static let normalKey = "AppScrollNormal"

    /// - Parameters:
    ///   - settleDelay: How long an app has to stay in front, so passing
    ///     through one with Cmd-Tab writes nothing.
    ///   - recheckDelay: How long after the mouse returns to apply again: the
    ///     agent writes its saved wheel mode to a mouse that reconnects.
    init(driver: ScrollDriver, store: UserDefaults,
         settleDelay: Duration = .milliseconds(300), recheckDelay: Duration = .seconds(3)) {
        self.driver = driver
        self.store = store
        self.settleDelay = settleDelay
        self.recheckDelay = recheckDelay
        profiles = Self.load(Self.profilesKey, from: store) ?? [:]
        normal = Self.load(Self.normalKey, from: store)
    }

    func scroll(for app: String) -> AppScroll { profiles[app] ?? .none }

    func set(_ scroll: AppScroll, for app: String) {
        profiles[app] = scroll.isEmpty ? nil : scroll
        save(profiles, Self.profilesKey)
        settle()
    }

    func remove(_ app: String) { set(.none, for: app) }

    /// `app` came to the front. MXBar itself doesn't wait, so its pages show
    /// and change the normal settings.
    func frontChanged(to app: String?, isMXBar: Bool = false) {
        front = app
        waiting?.cancel()
        waiting = Task { [weak self, settleDelay] in
            if !isMXBar { try? await Task.sleep(for: settleDelay) }
            guard !Task.isCancelled else { return }
            self?.settle()
        }
    }

    /// The agent reported the mouse. One that just returned may have lost the
    /// app's wheel mode, or still have it.
    func mouseSeen(online: Bool) {
        defer { isOnline = online }
        guard online, !isOnline else { return }
        settle()
        recheck?.cancel()
        recheck = Task { [weak self, recheckDelay] in
            try? await Task.sleep(for: recheckDelay)
            guard !Task.isCancelled else { return }
            self?.settle()
        }
    }

    /// MXBar is quitting: go back to the normal settings now. If that fails
    /// they stay saved, and the next launch restores them.
    func quit() {
        waiting?.cancel()
        recheck?.cancel()
        front = nil
        if let normal, driver.restoreScrollNow(normal) { self.normal = nil }
    }

    /// Finish any switch under way, for the tests.
    func settled() async {
        await waiting?.value
        while let switching { await switching.value }
    }

    /// Bring the settings in line with the app in front, one switch at a time.
    private func settle() {
        isOutOfDate = true
        guard switching == nil else { return }
        switching = Task {
            while isOutOfDate {
                isOutOfDate = false
                // A mouse that's asleep or away is picked up by `mouseSeen`.
                try? await switchOnce()
            }
            switching = nil
        }
    }

    private func switchOnce() async throws {
        guard let wanted = front.flatMap({ profiles[$0] }) else {
            guard let normal else { return }
            do {
                try await driver.applyScroll(.none, over: normal)
            } catch PointerError.Asleep {
                // Speed and smoothing are back; only the wheel is left. Drop
                // them, so a change made before the mouse wakes is kept.
                self.normal = NormalScroll(sensitivity: nil, smooth: nil, wheel: normal.wheel)
                throw PointerError.Asleep
            }
            self.normal = nil
            return
        }
        let base = try await normalToKeep(for: wanted)
        try await driver.applyScroll(wanted, over: base)
        if wanted.wheel == nil, base.wheel != nil { normal?.wheel = nil }
    }

    /// The settings to go back to after `app`'s, read from the mouse and saved
    /// if they aren't yet. The wheel can also be changed with its own button,
    /// so its mode is only taken over, and put back, for an app that sets it.
    private func normalToKeep(for app: AppScroll) async throws -> NormalScroll {
        let saved = normal
        if let saved, saved.sensitivity != nil, saved.smooth != nil,
           app.wheel == nil || saved.wheel != nil { return saved }
        let now = try await driver.normalScroll()
        let base = NormalScroll(sensitivity: saved?.sensitivity ?? now.sensitivity,
                                smooth: saved?.smooth ?? now.smooth,
                                wheel: saved?.wheel ?? (app.wheel == nil ? nil : now.wheel))
        normal = base
        return base
    }

    private func save(_ value: (some Encodable)?, _ key: String) {
        store.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }

    private static func load<Value: Decodable>(_ key: String, from store: UserDefaults) -> Value? {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }
}

extension AppScrollModel {
    /// Follow the app in front, and restore the normal settings on quitting.
    /// Runs for as long as MXBar does.
    func followFrontApp() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                           object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.readFrontApp() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.quit() }
        }
        readFrontApp()
    }

    private func readFrontApp() {
        let app = NSWorkspace.shared.frontmostApplication
        frontChanged(to: app?.bundleIdentifier, isMXBar: app == .current)
    }
}
