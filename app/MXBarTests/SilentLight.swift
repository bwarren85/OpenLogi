/// A light that's plugged in and sends nowhere, for tests that only read the
/// model.
final class SilentLight: KeyLightSending {
    var isDonglePresent = true
    var failure: KeyLightFailure?
    var channel = KeyLightChannel.all
    var onDongleChange: ((Bool) -> Void)?
    func send(_ commands: [KeyLightCommand]) {}
    func sendNow(_ commands: [KeyLightCommand]) {}
    func drag(_ command: KeyLightCommand) {}
}
