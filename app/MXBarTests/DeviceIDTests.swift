import Testing

struct DeviceIDTests {
    @Test func theAnywhereStaysHiddenUntilItsNeeded() {
        #expect(DeviceID.shown == [.master, .brio])
    }

    @Test func everyDeviceHasItsOwnName() {
        #expect(Set(DeviceID.allCases.map(\.displayName)).count == DeviceID.allCases.count)
    }
}
