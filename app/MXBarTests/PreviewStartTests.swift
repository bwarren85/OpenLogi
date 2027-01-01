import Foundation
import Testing

/// The order a preview starts in, with the camera's use changing under it:
/// whose picture could change, and that the lock is always given back.
struct PreviewStartTests {
    /// A camera that answers from a script and writes down what's done to it.
    private final class Camera: PreviewHardware {
        enum Step: Equatable { case use, lock, unlock, open, setFormat, close, run }

        private var uses: [CameraUse]
        private var locks: [Bool]
        private let opens: Bool, runs: Bool
        private(set) var steps: [Step] = []
        private(set) var pauses: [TimeInterval] = []
        private(set) var locksTaken = 0, locksReturned = 0
        /// Called after each step, for what happens meanwhile.
        var after: (Step) -> Void = { _ in }

        /// `uses` and `locks` answer in turn, repeating the last.
        init(_ uses: CameraUse..., locks: [Bool] = [true], opens: Bool = true, runs: Bool = true) {
            (self.uses, self.locks, self.opens, self.runs) = (uses, locks, opens, runs)
        }

        private func did(_ step: Step) {
            steps.append(step)
            after(step)
        }

        func use() -> CameraUse {
            did(.use)
            return uses.count > 1 ? uses.removeFirst() : uses[0]
        }

        func lock() -> Bool {
            did(.lock)
            let isTaken = locks.count > 1 ? locks.removeFirst() : locks[0]
            if isTaken { locksTaken += 1 }
            return isTaken
        }

        func unlock() { locksReturned += 1; did(.unlock) }
        func open() -> Bool { did(.open); return opens }
        func setFormat() { did(.setFormat) }
        func close() { did(.close) }
        func run() -> Bool { did(.run); return runs }

        func start(picked: Bool = false, isCurrent: () -> Bool = { true }) -> PreviewStart {
            let start = PreviewStart.run(picked: picked, on: self, pause: { self.pauses.append($0) },
                                         isCurrent: isCurrent)
            // Whatever the ending: one lock kept while it runs, and otherwise
            // as many given back as were taken, never one too many.
            #expect(locksTaken <= 1)
            #expect(locksTaken - locksReturned == (start.ending == .running ? 1 : 0))
            return start
        }

        var setsFormat: Bool { steps.contains(.setFormat) }
    }

    @Test func aFreeCameraGetsTheSavedResolutionWithNoWait() {
        let camera = Camera(.free)
        #expect(camera.start() == PreviewStart(ending: .running))
        #expect(camera.steps == [.use, .lock, .open, .use, .setFormat, .run])
        #expect(camera.pauses.isEmpty)
    }

    /// The defect: Zoom starts after "free" and before the format is set,
    /// with the lock in hand.
    @Test func aCameraThatGetsBusyAfterTheFirstLookKeepsItsFormat() {
        let camera = Camera(.free, .inUse)
        #expect(camera.start() == PreviewStart(ending: .running, sharesCamera: true, keptFormat: .forOtherApp))
        #expect(!camera.setsFormat)
    }

    @Test func aCameraThatCantBeReadTheSecondTimeKeepsItsFormat() {
        let camera = Camera(.free, .unknown)
        #expect(camera.start() == PreviewStart(ending: .running, keptFormat: .unsure))
        #expect(!camera.setsFormat)
    }

    /// Nothing comes between the last look and the format but the format.
    @Test func theLastLookIsRightBeforeTheFormat() throws {
        let camera = Camera(.free)
        _ = camera.start()
        let format = try #require(camera.steps.firstIndex(of: .setFormat))
        #expect(camera.steps[format - 1] == .use)
        #expect(camera.steps[..<format].contains(.lock))
    }

    /// An app that stops and starts its stream looks free in between.
    @Test func aCameraInUseThatLooksFreeForAMomentKeepsItsFormat() {
        let camera = Camera(.inUse, .inUse, .free)
        #expect(camera.start().keptFormat == .forOtherApp)
        #expect(!camera.setsFormat)
    }

    @Test(arguments: [CameraUse.free, .inUse, .unknown])
    func withoutTheLockNothingIsTouched(use: CameraUse) {
        let camera = Camera(use, locks: [false])
        let start = camera.start()
        #expect(start == PreviewStart(ending: .refused(use.refusal), sharesCamera: use == .inUse))
        #expect(!camera.steps.contains(.open) && !camera.steps.contains(.run) && !camera.setsFormat)
        #expect(camera.steps.filter { $0 == .lock }.count == PreviewStart.lockTries)
        #expect(camera.locksTaken == 0)
    }

    /// The other app took the lock with it: the earlier "free" used to let an
    /// unlocked session start, and reset its picture.
    @Test func aCameraThatGetsBusyAndCantBeLockedIsSaidToBeBusy() {
        let camera = Camera(.free, .inUse, locks: [false])
        #expect(camera.start() == PreviewStart(ending: .refused(CameraUse.inUse.refusal), sharesCamera: true))
        let unsure = Camera(.free, .unknown, locks: [false])
        #expect(unsure.start() == PreviewStart(ending: .refused(CameraUse.unknown.refusal)))
    }

    @Test func aLockRefusedForAMomentIsAskedForAgain() {
        let camera = Camera(.free, locks: [false, true])
        #expect(camera.start().ending == .running)
        #expect(camera.setsFormat)
        #expect(camera.pauses == [CameraUse.retryPause])
    }

    @Test(arguments: [CameraUse.free, .inUse, .unknown])
    func aResolutionJustPickedIsSetWhoeverIsUsingTheCamera(use: CameraUse) {
        let camera = Camera(use)
        let start = camera.start(picked: true)
        #expect(start == PreviewStart(ending: .running, sharesCamera: use == .inUse))
        #expect(camera.setsFormat)
    }

    @Test func aPickWithoutTheLockIsStillRefused() {
        let camera = Camera(.inUse, locks: [false])
        #expect(camera.start(picked: true).ending == .refused(CameraUse.inUse.refusal))
        #expect(!camera.setsFormat)
    }

    /// A pick that was refused, then Try Again, through the state that says
    /// whether a start was picked. The refusal used up the permission.
    @Test func tryingAgainAfterARefusedPickKeepsTheOtherAppsFormat() {
        var request = PreviewRequest()
        request.pick(PreviewMode(width: 3840, height: 2160, fps: 30), isShowing: true)
        let refused = Camera(.inUse, locks: [false])
        #expect(refused.start(picked: request.takePick()).ending == .refused(CameraUse.inUse.refusal))
        let again = Camera(.inUse)
        #expect(again.start(picked: request.takePick()).keptFormat == .forOtherApp)
        #expect(!again.setsFormat)
    }

    /// Stopped or started again after each step that can take a while: the
    /// format is left alone and the lock is given back.
    @Test(arguments: [Camera.Step.use, .lock, .open])
    private func aStartThatWasReplacedLeavesTheCameraAlone(step: Camera.Step) {
        for picked in [false, true] {
            let camera = Camera(.free)
            var isCurrent = true
            camera.after = { if $0 == step { isCurrent = false } }
            #expect(camera.start(picked: picked) { isCurrent }.ending == .superseded)
            #expect(!camera.setsFormat)
            #expect(!camera.steps.contains(.run))
            #expect(camera.locksTaken == (step == .use ? 0 : 1))
            #expect(camera.steps.contains(.close) == camera.steps.contains(.open))
        }
    }

    @Test func aStartReplacedWhileItWaitsForTheLockStopsAsking() {
        let camera = Camera(.free, locks: [false])
        var isCurrent = true
        camera.after = { if $0 == .lock { isCurrent = false } }
        #expect(camera.start { isCurrent }.ending == .superseded)
        #expect(camera.steps == [.use, .lock])
    }

    @Test func aSessionThatWontTakeTheCameraOrRunGivesTheLockBack() {
        let notAdded = Camera(.free, opens: false)
        #expect(notAdded.start().ending == .notAdded)
        #expect(notAdded.steps.last == .unlock)
        let notStarted = Camera(.free, runs: false)
        #expect(notStarted.start().ending == .notStarted)
        #expect(notStarted.steps.last == .unlock)
    }

    /// Bounded: a camera that never answers costs two seconds and no more.
    @Test func aCameraThatNeverAnswersStartsAsItIs() {
        let camera = Camera(.unknown)
        #expect(camera.start().keptFormat == .unsure)
        #expect(camera.pauses.reduce(0, +) <= 2)
    }
}
