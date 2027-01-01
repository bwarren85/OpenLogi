import Foundation
import Testing

/// Whether the preview may choose the camera's format, when CoreMediaIO
/// can't always say who is using the camera.
struct CameraUseTests {
    /// Answers in turn, repeating the last, and counts the pauses between.
    private final class Script {
        private var answers: [CameraUse]
        private(set) var asked = 0
        private(set) var pauses: [TimeInterval] = []

        init(_ answers: CameraUse...) { self.answers = answers }

        func probe() -> CameraUse {
            asked += 1
            return answers.count > 1 ? answers.removeFirst() : answers[0]
        }

        func pause(_ time: TimeInterval) { pauses.append(time) }

        func settle(isCurrent: () -> Bool = { true }) -> CameraUse {
            CameraUse.settled(probe: probe, pause: pause, isCurrent: isCurrent)
        }
    }

    @Test func aFreeCameraIsKnownAtOnce() {
        let script = Script(.free)
        #expect(script.settle() == .free)
        #expect(script.asked == 1)
        #expect(script.pauses.isEmpty)
    }

    /// Asked again and again, and never rounded to "free". (How a lookup that
    /// fails becomes "unknown" is `aLookupWithNoAnswerIsUnknown`.)
    @Test func aCameraThatStaysUnreadableStaysUnknown() {
        let script = Script(.unknown)
        #expect(script.settle() == .unknown)
        #expect(script.asked == CameraUse.tries)
        // Bounded: no pause after the last try.
        #expect(script.pauses.count == CameraUse.tries - 1)
        #expect(script.pauses.reduce(0, +) <= 2)
    }

    /// CoreMediaIO lists the camera a moment after it comes back on the KVM.
    @Test func aCameraListedAMomentLaterIsRead() {
        let free = Script(.unknown, .unknown, .free)
        #expect(free.settle() == .free)
        #expect(free.asked == 3)
        let busy = Script(.unknown, .inUse, .inUse)
        #expect(busy.settle() == .inUse)
    }

    @Test func inUseIsConfirmedBeforeItsBelieved() {
        let script = Script(.inUse, .inUse)
        #expect(script.settle() == .inUse)
        #expect(script.asked == 2)
        #expect(script.pauses == [CameraUse.confirmPause])
    }

    /// This process's own session, still winding down.
    @Test func inUseThatClearsOnTheSecondLookIsFree() {
        #expect(Script(.inUse, .free).settle() == .free)
    }

    @Test func inUseThatCantBeReadAgainIsStillInUse() {
        #expect(Script(.inUse, .unknown).settle() == .inUse)
    }

    @Test func aStartThatWasReplacedStopsAsking() {
        let script = Script(.unknown)
        #expect(script.settle { script.asked < 2 } == .unknown)
        #expect(script.asked == 2)
    }

    @Test(arguments: [CameraUse.inUse, .unknown])
    func onlyAKnownFreeCameraHasItsFormatChosen(use: CameraUse) {
        #expect(CameraUse.free.setsFormat(picked: false))
        #expect(!use.setsFormat(picked: false))
    }

    /// The rule only: that a pick is then applied is `PreviewStartTests`'.
    @Test(arguments: [CameraUse.free, .inUse, .unknown])
    func aResolutionJustPickedMayBeSetWhoeverIsUsingTheCamera(use: CameraUse) {
        #expect(use.setsFormat(picked: true))
        #expect(use.keptFormat(picked: true) == nil)
    }

    /// Where "can't read" once became "free": the lookup itself.
    @Test func aLookupWithNoAnswerIsUnknown() {
        #expect(CameraUse(find: { nil as Int? }, isRunning: { _ in false }) == .unknown)
        #expect(CameraUse(find: { 7 }, isRunning: { _ in nil }) == .unknown)
    }

    @Test func aLookupThatAnswersIsBelieved() {
        #expect(CameraUse(find: { 7 }, isRunning: { _ in true }) == .inUse)
        #expect(CameraUse(find: { 7 }, isRunning: { _ in false }) == .free)
    }

    @Test(arguments: [
        (CameraUse.free, CameraUse.free, CameraUse.free),
        (.free, .inUse, .inUse), (.free, .unknown, .unknown),
        (.inUse, .free, .inUse), (.inUse, .unknown, .inUse),
        (.unknown, .free, .unknown), (.unknown, .inUse, .inUse),
    ])
    func onlyACameraFreeBothTimesIsFree(first: CameraUse, later: CameraUse, settled: CameraUse) {
        #expect(first.followed(by: later) == settled)
    }

    /// Only a camera known to be in use is said to be.
    @Test func theRefusalSaysOnlyWhatIsKnown() {
        #expect(CameraUse.inUse.refusal.contains("busy in another app"))
        #expect(!CameraUse.unknown.refusal.contains("busy"))
        #expect(CameraUse.unknown.refusal.contains("tell whether another app is using it"))
        #expect(!CameraUse.free.refusal.contains("another app"))
    }

    @Test func aFormatLeftAloneSaysWhy() {
        #expect(CameraUse.free.keptFormat(picked: false) == nil)
        #expect(CameraUse.inUse.keptFormat(picked: false) == .forOtherApp)
        #expect(CameraUse.unknown.keptFormat(picked: false) == .unsure)
    }
}
