import Foundation
import Testing

struct FormattingTests {
    private func battery(_ percent: UInt8?, _ level: ChargeLevel, _ power: PowerState) -> Battery {
        Battery(percent: percent, level: level, power: power)
    }

    @Test func batteryShowsThePercentageAndPowerState() {
        #expect(battery(80, .good, .discharging).label == "80%")
        #expect(battery(80, .good, .charging).label == "80%, charging")
        #expect(battery(100, .full, .full).label == "100%, full")
    }

    @Test func batteryWithoutAPercentageShowsItsLevel() {
        #expect(battery(nil, .low, .discharging).label == "Low")
        #expect(battery(nil, .critical, .charging).label == "Critical, charging")
    }

    @Test func aPreviewModeIsShortEnoughForTheToolbar() {
        #expect(PreviewMode(width: 1920, height: 1080, fps: 30).shortLabel == "1080p · 30")
        #expect(PreviewMode(width: 3840, height: 2160, fps: 60).shortLabel == "4K · 60")
    }

    /// The official OpenLogi app is gone; its agent is MXBar's helper.
    @Test(arguments: [ConnectionState.connecting, .connected, .agentNotRunning, .agentOutdated, .appOutdated])
    func connectionMessagesNameMXBarAgent(state: ConnectionState) {
        #expect(state.summary.contains("Emmex Agent"))
        #expect(!(state.summary + (state.recovery(agentIsRegistered: true) ?? "")).contains("OpenLogi"))
    }

    @Test func anUnregisteredAgentIsntPromisedARestart() {
        #expect(ConnectionState.agentNotRunning.recovery(agentIsRegistered: false) == nil)
        #expect(ConnectionState.agentOutdated.recovery(agentIsRegistered: false) != nil)
    }

    @Test func onlyProblemsSuggestWhatToDo() {
        #expect(ConnectionState.connected.recovery(agentIsRegistered: true) == nil)
        #expect(ConnectionState.connecting.recovery(agentIsRegistered: true) == nil)
        for state in [ConnectionState.agentNotRunning, .agentOutdated, .appOutdated, .failed(message: "x")] {
            #expect(state.recovery(agentIsRegistered: true) != nil)
            #expect(!state.isConnected)
        }
        #expect(ConnectionState.failed(message: "Socket closed").summary == "Socket closed")
    }

    @Test func aRoughTimeIsToTheNearestHalfHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        func time(_ hour: Int, _ minute: Int, _ locale: String) throws -> String {
            let date = try #require(calendar.date(from: DateComponents(
                year: 2026, month: 12, day: 22, hour: hour, minute: minute)))
            // Some locales put a narrow space before "pm".
            return date.roughTime(calendar: calendar, locale: Locale(identifier: locale))
                .replacing("\u{202F}", with: " ")
        }
        #expect(try time(14, 9, "en_AU") == "2 pm")
        #expect(try time(14, 20, "en_AU") == "2:30 pm")
        #expect(try time(23, 50, "en_AU") == "12 am")
        #expect(try time(14, 9, "en_GB") == "14:00")
    }
}
