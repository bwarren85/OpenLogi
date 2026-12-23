import Testing

struct DevicePageKindTests {
    @Test(arguments: [DeviceID.master, .anywhere])
    func aMouseKeepsItsPageWhenItIsNotFound(id: DeviceID) {
        #expect(DevicePageKind(id, isFound: true) == .mouse)
        #expect(DevicePageKind(id, isFound: false) == .mouseAway)
    }

    /// The light on its picture is set up there, with or without the camera.
    @Test func theBrioAlwaysHasOne() {
        #expect(DevicePageKind(.brio, isFound: true) == .camera)
        #expect(DevicePageKind(.brio, isFound: false) == .cameraAway)
    }

    /// Hiding the panels means nothing on a page without any.
    @Test func onlyAMissingMouseHasNoPanels() {
        #expect(!DevicePageKind.mouseAway.hasPanels)
        for page in [DevicePageKind.mouse, .camera, .cameraAway] {
            #expect(page.hasPanels)
        }
    }
}
