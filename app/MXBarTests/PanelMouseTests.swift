import Testing

struct PanelMouseTests {
    private static let battery = Battery(percent: 60, level: .good, power: .discharging)

    private func mouse(online: Bool = true, battery: Battery? = Self.battery) -> Mouse {
        Mouse(name: "", transport: .bolt, online: online, battery: battery,
              settingsRevision: 0, hasIdentity: true)
    }

    @Test func everyConnectedMouseShowsAndTwoNeedNames() {
        let mice = PanelMouse.connected { $0 == .brio ? nil : mouse() }
        #expect(mice.map(\.id) == [.master, .anywhere])
        #expect(mice.needNames)
        #expect(Set(mice.map(\.shortName)).count == 2)
    }

    /// The rest of the app leaves it out, but its battery can still run out.
    @Test func theAnywhereAloneShowsWithoutAName() {
        let mice = PanelMouse.connected { $0 == .anywhere ? mouse() : nil }
        #expect(mice == [PanelMouse(id: .anywhere, battery: Self.battery)])
        #expect(!mice.needNames)
    }

    @Test func asleepOrSilentMiceAreLeftOut() {
        #expect(PanelMouse.connected { _ in mouse(online: false) }.isEmpty)
        #expect(PanelMouse.connected { _ in mouse(battery: nil) }.isEmpty)
    }
}
