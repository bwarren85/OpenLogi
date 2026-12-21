import Foundation
import Testing

/// A mouse and config that remember what was written, following the bridge's
/// rules: the wheel is only touched when the normal settings include it.
@MainActor
private final class FakeMouse: ScrollDriver {
    var now = NormalScroll(sensitivity: 14, smooth: true,
                           wheel: WheelState(ratchet: true, threshold: 16, torque: 75))
    var isAsleep = false
    var applied: [AppScroll] = []

    func normalScroll() async throws -> NormalScroll {
        await Task.yield()
        if isAsleep { throw PointerError.Asleep }
        return now
    }

    func applyScroll(_ app: AppScroll, over normal: NormalScroll) async throws {
        await Task.yield()
        try write(app, over: normal)
    }

    func restoreScrollNow(_ normal: NormalScroll) -> Bool {
        (try? write(.none, over: normal)) != nil
    }

    private func write(_ app: AppScroll, over normal: NormalScroll) throws {
        applied.append(app)
        now.sensitivity = app.speed == nil ? normal.sensitivity ?? now.sensitivity : 100
        now.smooth = app.smooth ?? normal.smooth ?? now.smooth
        guard let wheel = normal.wheel else { return }
        if isAsleep { throw PointerError.Asleep }
        now.wheel = switch app.wheel {
        case nil: wheel
        case .ratchet: WheelState(ratchet: true, threshold: nil, torque: wheel.torque)
        case .smartShift: WheelState(ratchet: true, threshold: wheel.threshold ?? 16, torque: wheel.torque)
        case .freeSpin: WheelState(ratchet: false, threshold: wheel.threshold, torque: wheel.torque)
        }
    }
}

@MainActor
final class AppScrollModelTests {
    private let suite = "mxbar-tests-\(UUID().uuidString)"
    private let store: UserDefaults
    private let mouse = FakeMouse()
    private let usual: NormalScroll

    private let game = "com.example.game"
    private let other = "com.example.other"

    init() throws {
        store = try #require(UserDefaults(suiteName: suite))
        usual = mouse.now
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func model(recheck: Duration = .seconds(60)) -> AppScrollModel {
        AppScrollModel(driver: mouse, store: store, settleDelay: .milliseconds(5), recheckDelay: recheck)
    }

    private func bring(_ app: String?, toFrontOf model: AppScrollModel) async {
        model.frontChanged(to: app)
        await model.settled()
    }

    @Test func anAppsSettingsApplyInFrontAndTheNormalOnesComeBack() async {
        let model = model()
        model.set(AppScroll(speed: 100, smooth: false, wheel: .ratchet), for: game)
        await bring(game, toFrontOf: model)
        #expect(mouse.now == NormalScroll(sensitivity: 100, smooth: false,
                                          wheel: WheelState(ratchet: true, threshold: nil, torque: 75)))
        await bring("com.apple.finder", toFrontOf: model)
        #expect(mouse.now == usual)
        #expect(model.normal == nil)
    }

    @Test func appsWithoutSettingsWriteNothing() async {
        let model = model()
        await bring("com.apple.finder", toFrontOf: model)
        await bring(nil, toFrontOf: model)
        #expect(mouse.applied.isEmpty)
    }

    @Test func passingThroughAnAppWritesNothing() async {
        let model = model()
        model.set(AppScroll(speed: 100, smooth: nil, wheel: nil), for: game)
        model.frontChanged(to: game)
        model.frontChanged(to: "com.apple.finder")
        await model.settled()
        #expect(mouse.applied.isEmpty)
    }

    @Test func goingFromOneAppToAnotherKeepsTheNormalSettings() async {
        let model = model()
        model.set(AppScroll(speed: 100, smooth: false, wheel: nil), for: game)
        model.set(AppScroll(speed: nil, smooth: nil, wheel: .freeSpin), for: other)
        await bring(game, toFrontOf: model)
        await bring(other, toFrontOf: model)
        #expect(mouse.now == NormalScroll(sensitivity: 14, smooth: true,
                                          wheel: WheelState(ratchet: false, threshold: 16, torque: 75)))
        await bring(game, toFrontOf: model)
        #expect(mouse.now.wheel == usual.wheel)
        await bring(nil, toFrontOf: model)
        #expect(mouse.now == usual)
    }

    @Test func aWheelTheAppDoesntSetIsLeftToItsButton() async {
        let model = model()
        model.set(AppScroll(speed: 100, smooth: nil, wheel: nil), for: game)
        await bring(game, toFrontOf: model)
        mouse.now.wheel?.ratchet = false // the button behind the wheel
        await bring(nil, toFrontOf: model)
        #expect(mouse.now.wheel?.ratchet == false)
        #expect(mouse.now.sensitivity == 14)
    }

    @Test func afterACrashTheNormalSettingsComeBack() async {
        let crashed = model()
        crashed.set(AppScroll(speed: 100, smooth: false, wheel: .freeSpin), for: game)
        await bring(game, toFrontOf: crashed)

        let next = model()
        #expect(next.normal == usual)
        next.mouseSeen(online: true)
        await next.settled()
        #expect(mouse.now == usual)
        #expect(model().normal == nil)
    }

    @Test func aCrashWithTheGameStillInFrontKeepsTheRightNormalSettings() async {
        let crashed = model()
        crashed.set(AppScroll(speed: 100, smooth: false, wheel: .freeSpin), for: game)
        await bring(game, toFrontOf: crashed)

        let next = model()
        await bring(game, toFrontOf: next)
        await bring(nil, toFrontOf: next)
        #expect(mouse.now == usual)
    }

    @Test func aMouseAsleepWhenTheAppClosesIsRestoredWhenItWakes() async {
        let model = model()
        model.set(AppScroll(speed: 100, smooth: nil, wheel: .freeSpin), for: game)
        await bring(game, toFrontOf: model)
        mouse.isAsleep = true
        model.mouseSeen(online: false)
        await bring(nil, toFrontOf: model)
        #expect(model.normal?.wheel == usual.wheel)
        mouse.isAsleep = false
        model.mouseSeen(online: true)
        await model.settled()
        #expect(mouse.now == usual)
        #expect(model.normal == nil)
    }

    @Test func aChangeMadeWhileTheMouseSleepsIsKeptWhenItWakes() async {
        let model = model()
        model.set(AppScroll(speed: 100, smooth: nil, wheel: .freeSpin), for: game)
        await bring(game, toFrontOf: model)
        mouse.isAsleep = true
        model.mouseSeen(online: false)
        await bring(nil, toFrontOf: model)
        mouse.now.sensitivity = 30 // the user, on the mouse page
        mouse.now.smooth = false
        mouse.isAsleep = false
        model.mouseSeen(online: true)
        await model.settled()
        #expect(mouse.now == NormalScroll(sensitivity: 30, smooth: false, wheel: usual.wheel))
        #expect(model.normal == nil)
    }

    @Test func aMouseThatReturnsMidGameGetsTheAppsWheelModeAgain() async throws {
        let model = model(recheck: .milliseconds(20))
        model.set(AppScroll(speed: nil, smooth: nil, wheel: .freeSpin), for: game)
        await bring(game, toFrontOf: model)
        model.mouseSeen(online: false)
        model.mouseSeen(online: true)
        await model.settled()
        mouse.now.wheel = usual.wheel // the agent's saved mode, written late
        for _ in 0..<200 where mouse.now.wheel?.ratchet != false {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(mouse.now.wheel?.ratchet == false)
        #expect(model.normal == usual)
    }

    @Test func quittingRestoresOrLeavesItToTheNextLaunch() async {
        let first = model()
        first.set(AppScroll(speed: 100, smooth: nil, wheel: .ratchet), for: game)
        await bring(game, toFrontOf: first)
        mouse.isAsleep = true
        first.quit()
        #expect(first.normal == usual)

        mouse.isAsleep = false
        first.quit()
        #expect(mouse.now == usual)
        #expect(first.normal == nil)
    }

    @Test func removingTheAppInFrontRestoresAtOnce() async {
        let model = model()
        model.set(AppScroll(speed: 100, smooth: nil, wheel: nil), for: game)
        await bring(game, toFrontOf: model)
        model.remove(game)
        await model.settled()
        #expect(mouse.now == usual)
        #expect(model.profiles.isEmpty)
    }

    @Test func profilesAreSavedAndEmptyOnesAreNot() {
        let first = model()
        first.set(AppScroll(speed: 25, smooth: nil, wheel: .smartShift), for: game)
        first.set(.none, for: other)
        #expect(model().profiles == [game: AppScroll(speed: 25, smooth: nil, wheel: .smartShift)])
    }
}
