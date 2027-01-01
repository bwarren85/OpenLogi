import Testing

/// The Format menus and the line under them, above all when the preview was
/// refused: the camera's resolutions are known and nothing is streaming.
struct StreamChoicesTests {
    private static func mode(_ width: UInt32, _ height: UInt32, _ fps: UInt32) -> PreviewMode {
        PreviewMode(width: width, height: height, fps: fps)
    }
    private static let modes = [mode(3840, 2160, 30), mode(1920, 1080, 60), mode(1920, 1080, 30),
                                mode(1280, 720, 30), mode(640, 480, 30)]
    private let hd = FrameSize(width: 1920, height: 1080)

    @Test func aRefusedPreviewOffersItsResolutionsAndNoRates() {
        let refused = StreamChoices(modes: Self.modes, active: nil)
        #expect(refused.sizes.map(\.height) == [2160, 1080, 720])
        #expect(refused.canPickSize)
        #expect(refused.rates.isEmpty)
        #expect(!refused.canPickRate)
        // Picking one still means something: its fastest listed rate.
        #expect(refused.mode(for: hd) == Self.mode(1920, 1080, 60))
    }

    @Test func aRunningPreviewOffersBoth() {
        let running = StreamChoices(modes: Self.modes, active: Self.mode(1920, 1080, 30))
        #expect(running.canPickSize && running.canPickRate)
        #expect(running.rates == [30, 60])
        #expect(running.mode(for: FrameSize(width: 3840, height: 2160)) == Self.mode(3840, 2160, 30))
        // The rate is kept where the size has it.
        #expect(running.mode(for: FrameSize(width: 1280, height: 720))?.fps == 30)
    }

    @Test func anotherAppsOddSizeAndRateAreListed() {
        let shared = StreamChoices(modes: Self.modes, active: Self.mode(640, 480, 15))
        #expect(shared.sizes.last == FrameSize(width: 640, height: 480))
        #expect(shared.rates == [15, 30])
    }

    @Test func nothingIsPickedWhileItStartsOrBeforeTheCameraIsKnown() {
        let starting = StreamChoices(modes: Self.modes, active: Self.mode(1920, 1080, 30), isStarting: true)
        #expect(!starting.canPickSize && !starting.canPickRate)
        let unknown = StreamChoices(modes: [], active: nil)
        #expect(!unknown.canPickSize && !unknown.canPickRate)
    }

    /// A refused preview left the camera alone, so nothing it says may sound
    /// as if a resolution was applied anywhere.
    @Test func aPreviewThatDidNotStartClaimsNoResolution() {
        for sharesCamera in [false, true] {
            let note = StreamChoices(modes: Self.modes, active: nil).note(hasFailed: true, sharesCamera: sharesCamera, keptFormat: nil)
            #expect(note.hasPrefix("The preview isn’t running."))
            #expect(!note.contains("This resolution"))
            #expect(!note.contains("is showing"))
        }
    }

    /// The camera has modes, and none that's offered.
    @Test func modesThatAreNotOfferedAreNotAChoice() {
        let odd = Self.mode(640, 480, 30)
        let failed = StreamChoices(modes: [odd], active: nil)
        #expect(failed.sizes.isEmpty)
        #expect(!failed.canPickSize && !failed.canPickRate)
        #expect(!failed.note(hasFailed: true, sharesCamera: false, keptFormat: nil).contains("Picking"))
        // Streaming at it, for another app, it's on the menu.
        let shared = StreamChoices(modes: [odd], active: odd)
        #expect(shared.sizes == [FrameSize(width: 640, height: 480)])
        #expect(shared.canPickSize && shared.canPickRate)
    }

    /// The camera couldn't be opened at all, so the menu is empty.
    @Test func withNothingToPickTheNoteDoesNotSayToPick() {
        let note = StreamChoices(modes: [], active: nil).note(hasFailed: true, sharesCamera: false, keptFormat: nil)
        #expect(!note.contains("Picking"))
    }

    @Test func aRunningPreviewSaysWhoElseItAffects() {
        func note(_ shares: Bool, _ kept: CameraUse.KeptFormat?) -> String {
            StreamChoices(modes: Self.modes, active: Self.modes[0]).note(hasFailed: false, sharesCamera: shares, keptFormat: kept)
        }
        #expect(note(true, .forOtherApp).contains("kept its resolution"))
        #expect(note(false, .unsure).contains("couldn’t tell"))
        #expect(note(true, nil).contains("also applies to the other app"))
        #expect(note(false, nil).contains("Apps that open the camera"))
    }
}
