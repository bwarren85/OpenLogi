import Testing

struct DeviceIDOpeningTests {
    @Test func aFreshLaunchOpensOnTheFirstDevice() {
        #expect(DeviceID.opening(requested: nil) == DeviceID.shown[0])
        #expect(DeviceID.opening(requested: nil) != .brio)
    }

    @Test func aShownDeviceCanBeAskedFor() {
        #expect(DeviceID.opening(requested: .brio) == .brio)
    }

    @Test func aDeviceTheWindowLeavesOutIsNotOpened() {
        let hidden = DeviceID.allCases.first { !DeviceID.shown.contains($0) }
        if let hidden { #expect(DeviceID.opening(requested: hidden) == DeviceID.shown[0]) }
    }
}
