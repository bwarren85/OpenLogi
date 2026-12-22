import Foundation
import IOKit.hid
import Observation
import os

/// What the light's model needs from the driver, so tests can stand in for it.
@MainActor
protocol KeyLightSending: AnyObject {
    /// The only device state there is: the light itself never reports any.
    var isDonglePresent: Bool { get }
    /// Why the last send failed; `nil` once one gets through.
    var failure: KeyLightFailure? { get }
    /// Which lights the next commands go to.
    var channel: KeyLightChannel { get set }
    /// Told when the dongle is plugged in (`true`) or pulled out.
    var onDongleChange: ((Bool) -> Void)? { get set }

    /// Send these in order, for switches and automation. They replace slider
    /// values of the same kind that are still waiting.
    func send(_ commands: [KeyLightCommand])
    /// Send these before returning, for quitting and sleep. Gives up waiting
    /// after a moment, so neither is held up.
    func sendNow(_ commands: [KeyLightCommand])
    /// A slider moved: send the latest value at a rate the light can take.
    func drag(_ command: KeyLightCommand)
}

/// A step macOS refused, with its error code. A radio packet lost on the way
/// to the light can't be noticed.
enum KeyLightFailure: Error, Equatable {
    case open(IOReturn)
    case send(IOReturn)

    /// What to tell the user.
    var message: String {
        switch self {
        case .open(kIOReturnNotPermitted): "macOS didn't let MXBar use the light's dongle."
        case .open(let code): "Couldn't open the light's dongle (\(Self.hex(code)))."
        case .send(let code): "The light's dongle didn't take the change (\(Self.hex(code)))."
        }
    }

    static func hex(_ code: IOReturn) -> String {
        String(format: "0x%08x", UInt32(bitPattern: code))
    }
}

/// Drives the key light through its USB dongle, which can come and go.
/// Without the dongle, sends do nothing.
@MainActor
@Observable
final class KeyLightDriver: KeyLightSending {
    /// The least time between two reports. To be tuned on the real light.
    nonisolated static let reportGap: Duration = .milliseconds(50)
    /// The least time between two live values of one slider: 20 a second. To
    /// be tuned on the real light.
    nonisolated static let dragInterval: Duration = .milliseconds(50)
    /// The longest `sendNow` holds up quitting or sleep.
    nonisolated static let flushLimit: DispatchTimeInterval = .milliseconds(500)

    private(set) var isDonglePresent = false
    private(set) var failure: KeyLightFailure?
    @ObservationIgnored var channel: KeyLightChannel
    @ObservationIgnored var onDongleChange: ((Bool) -> Void)?

    @ObservationIgnored private let dongle = KeyLightDongle(gap: KeyLightDriver.reportGap)
    @ObservationIgnored private var throttle = KeyLightThrottle(interval: KeyLightDriver.dragInterval)
    @ObservationIgnored private var dragging: Task<Void, Never>?

    init(channel: KeyLightChannel = .all) {
        self.channel = channel
        dongle.start { [weak self] present, failure in
            self?.dongleChanged(present: present, failure: failure)
        }
    }

    deinit { dongle.stop() }

    func send(_ commands: [KeyLightCommand]) {
        for command in commands { throttle.drop(command.kind) }
        submit(commands)
    }

    func sendNow(_ commands: [KeyLightCommand]) {
        send(commands)
        dongle.flush(limit: Self.flushLimit)
    }

    func drag(_ command: KeyLightCommand) {
        throttle.offer(command)
        guard dragging == nil else { return }
        dragging = Task { [weak self] in
            while let step = self?.nextDragStep() {
                switch step {
                // Waiting for each report means a slow dongle gets fewer
                // values, not a queue of old ones.
                case .send(let command): await self?.deliver([command])
                case .wait(let time): try? await Task.sleep(for: time)
                }
            }
        }
    }

    private func nextDragStep() -> KeyLightThrottle.Step? {
        let step = throttle.next(at: .now)
        if step == nil { dragging = nil }
        return step
    }

    /// Send and wait for the outcome.
    @discardableResult
    fileprivate func deliver(_ commands: [KeyLightCommand]) async -> KeyLightDongle.Outcome {
        await withCheckedContinuation { continuation in
            submit(commands) { continuation.resume(returning: $0) }
        }
    }

    private func submit(
        _ commands: [KeyLightCommand],
        then done: (@MainActor @Sendable (KeyLightDongle.Outcome) -> Void)? = nil
    ) {
        let channel = channel
        dongle.send(commands.map { keyLightReport(for: $0, channel: channel) }) { outcome in
            self.finish(outcome)
            done?(outcome)
        }
    }

    private func finish(_ outcome: KeyLightDongle.Outcome) {
        switch outcome {
        case .sent: failure = nil
        case .failed(let failure): self.failure = failure
        case .noDongle: break
        }
    }

    /// `failure` is why a dongle that appeared couldn't be opened. The last
    /// one goes either way: it says nothing about another dongle, or none.
    private func dongleChanged(present: Bool, failure: KeyLightFailure?) {
        isDonglePresent = present
        self.failure = failure
        onDongleChange?(present)
    }
}

/// The dongle itself. Everything here, macOS's callbacks included, runs on
/// one serial queue, which is what makes it safe to share. Answers go to the
/// main queue in the order things happened.
private final class KeyLightDongle: @unchecked Sendable {
    enum Outcome: Equatable {
        case sent
        case noDongle
        /// The first report that failed; the ones after it were still tried.
        case failed(KeyLightFailure)
    }

    /// Whether the dongle is there, and why it couldn't be opened if so.
    typealias Change = @MainActor @Sendable (_ present: Bool, _ failure: KeyLightFailure?) -> Void

    private static let vendorID = 0x0581
    private static let productID = 0x011D
    private static let log = Logger(subsystem: "com.bwarren85.mxbar", category: "KeyLight")

    private let queue = DispatchQueue(label: "mxbar.keylight", qos: .userInitiated)
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let gap: Duration
    private var onChange: Change?
    private var device: IOHIDDevice?
    private var isOpen = false
    private var lastReport: ContinuousClock.Instant?

    init(gap: Duration) {
        self.gap = gap
    }

    /// Start watching for the dongle. One already plugged in is reported too.
    func start(onChange: @escaping Change) {
        // Activating reports devices already present on the calling thread,
        // so it has to happen on the queue as well.
        queue.async { [self] in
            self.onChange = onChange
            IOHIDManagerSetDeviceMatching(
                manager,
                [kIOHIDVendorIDKey: Self.vendorID, kIOHIDProductIDKey: Self.productID] as CFDictionary)
            // The callbacks use this object, so it has to outlive them.
            let context = Unmanaged.passRetained(self)
            IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
                guard let context else { return }
                Unmanaged<KeyLightDongle>.fromOpaque(context).takeUnretainedValue().appeared(device)
            }, context.toOpaque())
            IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
                guard let context else { return }
                Unmanaged<KeyLightDongle>.fromOpaque(context).takeUnretainedValue().removed(device)
            }, context.toOpaque())
            IOHIDManagerSetDispatchQueue(manager, queue)
            IOHIDManagerSetCancelHandler(manager) { context.release() }
            IOHIDManagerActivate(manager)
        }
    }

    func stop() {
        queue.async { [self] in IOHIDManagerCancel(manager) }
    }

    /// Wait until everything queued so far is sent, or `limit` has passed.
    func flush(limit: DispatchTimeInterval) {
        let sent = DispatchSemaphore(value: 0)
        queue.async { sent.signal() }
        if sent.wait(timeout: .now() + limit) == .timedOut {
            Self.log.error("Gave up waiting for the last reports")
        }
    }

    /// Send the reports in order, `gap` apart.
    func send(_ reports: [[UInt8]], then done: @escaping @MainActor @Sendable (Outcome) -> Void) {
        queue.async { [self] in
            var outcome = device == nil ? Outcome.noDongle : .sent
            for report in reports {
                let result = send(report)
                if outcome == .sent { outcome = result }
            }
            onMain { [outcome] in done(outcome) }
        }
    }

    private func send(_ report: [UInt8]) -> Outcome {
        guard let device else { return .noDongle }
        // An open that failed is tried again, in case access was granted since.
        if !isOpen, let failure = open(device) { return .failed(failure) }
        if let lastReport {
            let wait = ContinuousClock.now.duration(to: lastReport + gap)
            if wait > .zero { Thread.sleep(forTimeInterval: wait / .seconds(1)) }
        }
        let code = IOHIDDeviceSetReport(
            device, kIOHIDReportTypeOutput, CFIndex(keyLightReportID), report, report.count)
        lastReport = .now
        guard code != kIOReturnSuccess else { return .sent }
        Self.log.error("Send failed: \(KeyLightFailure.hex(code), privacy: .public)")
        return .failed(.send(code))
    }

    private func appeared(_ device: IOHIDDevice) {
        self.device = device
        report(present: true, failure: open(device))
    }

    private func removed(_ device: IOHIDDevice) {
        guard device == self.device else { return }
        self.device = nil
        isOpen = false
        report(present: false, failure: nil)
    }

    private func open(_ device: IOHIDDevice) -> KeyLightFailure? {
        let code = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        isOpen = code == kIOReturnSuccess
        Self.log.notice("Dongle open returned \(KeyLightFailure.hex(code), privacy: .public)")
        return isOpen ? nil : .open(code)
    }

    private func report(present: Bool, failure: KeyLightFailure?) {
        guard let onChange else { return }
        onMain { onChange(present, failure) }
    }

    private func onMain(_ body: @escaping @MainActor @Sendable () -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated(body) }
    }
}

#if DEBUG
/// A launch check for the real light: with `MXBAR_LIGHT_CHECK` set, a Debug
/// build logs whether the dongle was found and opened, then sets the light to
/// 10% and, a second later, to 40%. It borrows the app's own driver, so the
/// dongle has one owner; `KeyLightModel` doesn't know about these two sends.
@MainActor
enum KeyLightCheck {
    private static let log = Logger(subsystem: "com.bwarren85.mxbar", category: "KeyLight")

    static func runIfAsked(with driver: KeyLightDriver) {
        guard ProcessInfo.processInfo.environment["MXBAR_LIGHT_CHECK"] != nil else { return }
        Task {
            // The dongle is reported a moment after the driver starts.
            for _ in 0..<20 where !driver.isDonglePresent {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard driver.isDonglePresent else {
                log.notice("Light check: no dongle found")
                return
            }
            log.notice("Light check: dongle found")
            await send(.brightness(10), with: driver)
            try? await Task.sleep(for: .seconds(1))
            await send(.brightness(40), with: driver)
        }
    }

    private static func send(_ command: KeyLightCommand, with driver: KeyLightDriver) async {
        let result = switch await driver.deliver([command]) {
        case .sent: "sent"
        case .noDongle: "no dongle"
        case .failed(let failure): failure.message
        }
        log.notice("Light check: \(String(describing: command), privacy: .public): \(result, privacy: .public)")
    }
}
#endif
