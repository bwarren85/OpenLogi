import Foundation
import Testing

/// Which line sits under the key light's sliders.
struct KeyLightNoteTests {
    private static let offer = KeepOffer(brightness: 90, kelvin: nil, differences: [.brighter])
    private static let offered = KeyLightModel.KeepPrompt.offer(offer, at: Date(timeIntervalSince1970: 0))
    private static let kept = KeyLightModel.KeepPrompt.kept(offer, at: Date(timeIntervalSince1970: 0), isWholeNight: false)

    private func note(isOn: Bool = true, brightness: Bool = false, temperature: Bool = false,
                      keep: KeyLightModel.KeepPrompt? = nil) -> KeyLightNote? {
        KeyLightNote(isOn: isOn, isBrightnessManual: brightness, isTemperatureManual: temperature, keepPrompt: keep)
    }

    @Test func aLightOnAndFollowingTheCurveSaysNothing() {
        #expect(note() == nil)
    }

    @Test func eitherLevelSetByHandIsManual() {
        #expect(note(brightness: true) == .manual)
        #expect(note(temperature: true) == .manual)
        #expect(note(brightness: true, temperature: true) == .manual)
    }

    /// Set by hand or not: while it's dark the levels are for the next time.
    @Test func aLightThatIsOffShowsLevelsForNextTime() {
        #expect(note(isOn: false) == .nextTime)
        #expect(note(isOn: false, temperature: true) == .nextTime)
    }

    @Test func anOfferOrItsReceiptComesFirst() {
        #expect(note(brightness: true, keep: Self.offered) == .keep(Self.offered))
        #expect(note(keep: Self.kept) == .keep(Self.kept))
        // A receipt stays until the panel closes, even if the light goes dark.
        #expect(note(isOn: false, keep: Self.kept) == .keep(Self.kept))
    }

    @Test func theHintsSayHowLongTheLevelsLast() {
        #expect(KeyLightNote.nextTime.hint == "Levels for next time")
        #expect(KeyLightNote.manual.hint == "Manual until the light turns off")
        #expect(KeyLightNote.keep(Self.offered).hint == nil)
    }
}

/// The same, read from the model as the views do.
@MainActor
struct KeyLightModelNoteTests {
    private final class SilentLight: KeyLightSending {
        var isDonglePresent = true
        var failure: KeyLightFailure?
        var channel = KeyLightChannel.all
        var onDongleChange: ((Bool) -> Void)?
        func send(_ commands: [KeyLightCommand]) {}
        func sendNow(_ commands: [KeyLightCommand]) {}
        func drag(_ command: KeyLightCommand) {}
    }

    private func model(keepDelay: Duration = .seconds(60)) -> KeyLightModel {
        KeyLightModel(driver: SilentLight(), store: TestStore(), keepDelay: keepDelay)
    }

    @Test func movingOneSliderIsManualAndUseAutoClearsIt() {
        let light = model()
        light.setOn(true)
        #expect(light.note == nil)
        light.commitTemperature(5200)
        #expect(light.note == .manual)
        // Brightness was never set by hand, so only the temperature goes back.
        light.useSchedule()
        #expect(light.note == nil)
        light.commitBrightness(40)
        #expect(light.note == .manual)
        light.useAutoBrightness()
        #expect(light.note == nil)
    }

    /// 1% is well off the curve at any hour, so the offer doesn't depend on
    /// when the test runs.
    @Test func theModelsOfferAndItsReceiptTakeTheLine() async throws {
        let light = model(keepDelay: .zero)
        light.setOn(true)
        light.commitBrightness(1)
        for _ in 0..<200 where light.keepPrompt == nil { try await Task.sleep(for: .milliseconds(10)) }
        let offered = try #require(light.keepPrompt)
        #expect(light.note == .keep(offered))
        light.keep()
        let kept = try #require(light.keepPrompt)
        #expect(kept != offered)
        #expect(light.note == .keep(kept))
        // Closing the panel forgets the receipt, and Keep went back to Auto.
        light.panelClosed()
        #expect(light.note == nil)
    }

    @Test func switchingOffLeavesLevelsForNextTime() {
        let light = model()
        light.setOn(true)
        light.commitBrightness(40)
        light.setOn(false)
        #expect(light.note == .nextTime)
        // The temperature alone leaves it dark.
        light.commitTemperature(5200)
        #expect(!light.isOn)
        #expect(light.note == .nextTime)
        // The brightness wakes it, and what's set by hand is then manual.
        light.commitBrightness(30)
        #expect(light.isOn)
        #expect(light.note == .manual)
    }
}
