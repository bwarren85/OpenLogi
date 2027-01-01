import Testing

/// What the menu bar panel shows for the camera, row by row of the table in
/// `docs/plans/phase-11.md`.
struct PanelCameraTests {
    private func camera(isFound: Bool? = true, _ preview: PanelCamera.Preview,
                        sharesCamera: Bool = false, isStreaming: Bool = false) -> PanelCamera {
        PanelCamera(isFound: isFound, preview: preview, sharesCamera: sharesCamera, isStreaming: isStreaming)
    }

    /// Whatever else is true: a camera that hasn't been looked for yet isn't
    /// reported missing.
    @Test(arguments: [PanelCamera.Preview.explaining, .waiting, .running])
    func theFirstScanIsStillSearching(preview: PanelCamera.Preview) {
        #expect(camera(isFound: nil, preview, isStreaming: true) == .searching)
    }

    @Test(arguments: [PanelCamera.Preview.explaining, .waiting, .running])
    func aCameraThatIsNotThereIsNotConnected(preview: PanelCamera.Preview) {
        #expect(camera(isFound: false, preview, sharesCamera: true, isStreaming: true) == .notConnected)
    }

    @Test func thePreviewsOwnMessageStandsAlone() {
        #expect(camera(.explaining, isStreaming: true) == .message)
    }

    /// Another app may already be streaming: until the preview runs, that
    /// can't be told from MXBar's own use, so it only says it's starting.
    @Test func aPreviewNotYetRunningIsStarting() {
        #expect(camera(.waiting) == .picture(.starting))
        #expect(camera(.waiting, sharesCamera: true, isStreaming: true) == .picture(.starting))
    }

    @Test func aRunningPreviewIsLiveOnceTheCameraCountsAsStreaming() {
        #expect(camera(.running, isStreaming: true) == .picture(.live))
    }

    /// The preview can say it's running a moment before the count catches up.
    @Test func aRunningPreviewNotYetCountedSaysNothing() {
        #expect(camera(.running) == .picture(.quiet))
    }

    @Test func aCameraAnotherAppHadAtTheStartIsShared() {
        #expect(camera(.running, sharesCamera: true, isStreaming: true) == .picture(.shared))
        #expect(camera(.running, sharesCamera: true) == .picture(.shared))
    }

    @Test func onlyAStreamGetsTheDot() {
        #expect(PanelCamera.PictureStatus.live.marksStream)
        #expect(PanelCamera.PictureStatus.shared.marksStream)
        #expect(!PanelCamera.PictureStatus.starting.marksStream)
        #expect(!PanelCamera.PictureStatus.quiet.marksStream)
    }

    @Test func everyStatusButTheQuietOneHasWords() {
        #expect(PanelCamera.PictureStatus.starting.label == "Starting camera…")
        #expect(PanelCamera.PictureStatus.live.label == "Live")
        #expect(PanelCamera.PictureStatus.shared.label == "In use by another app")
        #expect(PanelCamera.PictureStatus.quiet.label == nil)
    }
}
