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

    /// The official OpenLogi app is gone; its agent is MXBar's helper.
    @Test(arguments: [ConnectionState.connecting, .connected, .agentNotRunning, .agentOutdated, .appOutdated])
    func connectionMessagesNameMXBarAgent(state: ConnectionState) {
        #expect(state.summary.contains("MXBar Agent"))
        #expect(!(state.summary + (state.recovery ?? "")).contains("OpenLogi"))
    }

    @Test func onlyProblemsSuggestWhatToDo() {
        #expect(ConnectionState.connected.recovery == nil)
        #expect(ConnectionState.connecting.recovery == nil)
        for state in [ConnectionState.agentNotRunning, .agentOutdated, .appOutdated, .failed(message: "x")] {
            #expect(state.recovery != nil)
            #expect(!state.isConnected)
        }
        #expect(ConnectionState.failed(message: "Socket closed").summary == "Socket closed")
    }
}
