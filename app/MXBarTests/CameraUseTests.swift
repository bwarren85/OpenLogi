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

    /// The case behind the fix: a lookup that fails must not read as "free".
    @Test func aCameraThatCantBeReadStaysUnknown() {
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

    @Test(arguments: [CameraUse.free, .inUse, .unknown])
    func aResolutionJustPickedIsAlwaysSet(use: CameraUse) {
        #expect(use.setsFormat(picked: true))
        #expect(use.keptFormat(picked: true) == nil)
    }

    @Test(arguments: [CameraUse.free, .inUse, .unknown])
    func aLockedCameraMayAlwaysStart(use: CameraUse) {
        #expect(use.refusal(locked: true) == nil)
    }

    /// Without the lock the session would reset the camera's format, which
    /// is only nobody else's business when the camera is known to be free.
    @Test func withoutTheLockOnlyAFreeCameraStarts() {
        #expect(CameraUse.free.refusal(locked: false) == nil)
        #expect(CameraUse.inUse.refusal(locked: false) != nil)
        #expect(CameraUse.unknown.refusal(locked: false) != nil)
    }

    /// Only a camera known to be in use is said to be.
    @Test func theRefusalSaysOnlyWhatIsKnown() throws {
        let busy = try #require(CameraUse.inUse.refusal(locked: false))
        let unsure = try #require(CameraUse.unknown.refusal(locked: false))
        #expect(busy.contains("busy in another app"))
        #expect(!unsure.contains("busy"))
        #expect(unsure.contains("tell whether another app is using it"))
    }

    @Test func aFormatLeftAloneSaysWhy() {
        #expect(CameraUse.free.keptFormat(picked: false) == nil)
        #expect(CameraUse.inUse.keptFormat(picked: false) == .forOtherApp)
        #expect(CameraUse.unknown.keptFormat(picked: false) == .unsure)
    }
}
