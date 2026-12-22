import Foundation
import Testing

/// Runs small macOS tools in place of `shortcuts`, never a shortcut.
struct ShortcutSensorTests {
    private func sensor(_ command: String, limit: DispatchTimeInterval = .seconds(10)) -> ShortcutSensor {
        ShortcutSensor(command: URL(filePath: command), timeLimit: limit)
    }

    /// `echo` prints "run" and the name.
    @Test func theOutputsNumberIsTheReading() async throws {
        #expect(try await sensor("/bin/echo").lux(from: "15.99 lx") == 15.99)
    }

    @Test func outputWithoutANumberFails() async {
        await #expect(throws: RoomSensorFailure.noNumber) {
            try await sensor("/bin/echo").lux(from: "Room Lux")
        }
    }

    @Test func aFailedRunFails() async {
        await #expect(throws: RoomSensorFailure.failed(1)) {
            try await sensor("/usr/bin/false").lux(from: "Room Lux")
        }
    }

    @Test func aMissingCommandFails() async {
        await #expect(throws: RoomSensorFailure.notStarted) {
            try await sensor("/usr/bin/no-such-command").lux(from: "Room Lux")
        }
    }

    /// `yes` never ends by itself.
    @Test func aRunThatTakesTooLongIsEnded() async {
        await #expect(throws: RoomSensorFailure.timedOut) {
            try await sensor("/usr/bin/yes", limit: .milliseconds(50)).lux(from: "5")
        }
    }
}
