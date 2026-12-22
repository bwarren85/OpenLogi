import Foundation
import os

private let log = Logger(subsystem: "com.bwarren85.mxbar", category: "RoomSensor")

/// Reads the room's light, so tests can stand in for the shortcut.
protocol RoomSensorReading: Sendable {
    /// The lux that `shortcut` returns.
    func lux(from shortcut: String) async throws(RoomSensorFailure) -> Double
}

enum RoomSensorFailure: Error, Equatable {
    /// macOS couldn't start the command that runs shortcuts.
    case notStarted
    /// The command's exit status.
    case failed(Int32)
    case timedOut
    case noNumber

    /// What to tell the user. The exit status is in the log.
    var message: String {
        switch self {
        case .notStarted: "MXBar couldn't run the shortcut."
        case .failed: "The shortcut failed. Check its name, and that it runs in the Shortcuts app."
        case .timedOut: "The shortcut took too long."
        case .noNumber: "The shortcut didn't return a number."
        }
    }
}

/// Runs the shortcut with macOS's `shortcuts` command, off the main thread and
/// one at a time.
struct ShortcutSensor: RoomSensorReading {
    /// How long a run may take before it's ended.
    static let timeLimit: DispatchTimeInterval = .seconds(10)

    /// What to run, with "run" and the shortcut's name; tests use other tools.
    var command = URL(filePath: "/usr/bin/shortcuts")
    var timeLimit = ShortcutSensor.timeLimit

    private static let queue = DispatchQueue(label: "mxbar.roomsensor", qos: .utility)

    func lux(from shortcut: String) async throws(RoomSensorFailure) -> Double {
        let result = await withCheckedContinuation { continuation in
            Self.queue.async { continuation.resume(returning: run(shortcut)) }
        }
        if case .failure(let failure) = result {
            log.error("No reading: \(String(describing: failure), privacy: .public)")
        }
        return try result.get()
    }

    private func run(_ shortcut: String) -> Result<Double, RoomSensorFailure> {
        let process = Process()
        let output = Pipe()
        let ended = DispatchSemaphore(value: 0)
        process.executableURL = command
        process.arguments = ["run", shortcut]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in ended.signal() }
        do {
            try process.run()
        } catch {
            return .failure(.notStarted)
        }
        guard ended.wait(timeout: .now() + timeLimit) == .success else {
            process.terminate()
            // In case it ignores being asked.
            if ended.wait(timeout: .now() + .seconds(1)) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
            }
            return .failure(.timedOut)
        }
        guard process.terminationStatus == 0 else { return .failure(.failed(process.terminationStatus)) }
        // Read only now: a reading fits in the pipe many times over.
        let data = (try? output.fileHandleForReading.readToEnd()) ?? Data()
        guard let lux = RoomSensor.lux(in: String(decoding: data, as: UTF8.self)) else {
            return .failure(.noNumber)
        }
        return .success(lux)
    }
}
