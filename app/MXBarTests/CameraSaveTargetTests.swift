import Testing

/// Which profile the camera's bottom bar says changes are saved to
/// (`docs/plans/phase-12.md`).
struct CameraSaveTargetTests {
    private func panel(own: [String] = ["Desk"], active: String?) -> CameraPanel {
        CameraPanel(controls: [], autos: [], fov: nil,
                    profiles: ["default", "video_call"].map { Profile(id: $0, builtin: true) }
                        + own.map { Profile(id: $0, builtin: false) },
                    activeProfile: active, previewMode: nil, slowLink: nil)
    }

    @Test func aProfileOfOnesOwnIsSavedTo() {
        #expect(panel(active: "Desk").saveTarget == "Desk")
    }

    @Test func aBuiltInProfileTakesNoChanges() {
        #expect(panel(active: "video_call").saveTarget == nil)
    }

    @Test func customTakesNoChanges() {
        #expect(panel(active: nil).saveTarget == nil)
    }

    /// The camera can name a profile that has since been deleted.
    @Test func aProfileThatIsGoneIsNotSavedTo() {
        #expect(panel(active: "Gone").saveTarget == nil)
    }

    /// A saved profile can share a built-in one's name on screen; only the
    /// saved one takes changes.
    @Test func aSavedProfileNamedLikeABuiltInIsStillSavedTo() {
        #expect(panel(own: ["Default"], active: "Default").saveTarget == "Default")
        #expect(panel(own: ["Default"], active: "default").saveTarget == nil)
    }

    @Test func roomIsKeptOnlyWithProfilesOfOnesOwn() {
        #expect(panel(active: "video_call").hasOwnProfiles)
        #expect(!panel(own: [], active: "video_call").hasOwnProfiles)
    }
}
