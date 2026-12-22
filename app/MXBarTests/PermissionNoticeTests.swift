import Testing

struct PermissionNoticeTests {
    private func notice(inputMonitoring: Bool = true, accessibility: Bool = true,
                        deviceBlocked: Bool = false) -> PermissionNotice? {
        AgentPermissions(inputMonitoring: inputMonitoring, accessibility: accessibility,
                         deviceBlocked: deviceBlocked).notice
    }

    @Test func nothingMissingSaysNothing() {
        #expect(notice() == nil)
    }

    @Test func inputMonitoringComesBeforeAccessibility() {
        let notice = notice(inputMonitoring: false, accessibility: false)
        #expect(notice?.kind == .inputMonitoring)
        #expect(notice?.settingsURL?.absoluteString
            == "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
    }

    @Test func aBlockedDeviceHasNoPaneToOpen() {
        let notice = notice(accessibility: false, deviceBlocked: true)
        #expect(notice?.kind == .deviceBlocked)
        #expect(notice?.settingsURL == nil)
    }

    @Test func accessibilityAloneIsNamed() {
        let notice = notice(accessibility: false)
        #expect(notice?.kind == .accessibility)
        #expect(notice?.title == "MXBar Agent needs Accessibility")
        #expect(notice?.settingsURL?.absoluteString
            == "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }
}
