/// Something MXBar can tell the key light to do. The light also has a power
/// toggle, left out on purpose: it never reports its state, so a toggle could
/// drift out of step. Off is brightness 0, and any brightness wakes it.
enum KeyLightCommand: Equatable, Sendable {
    /// Percent; values outside 0–100 are clamped.
    case brightness(Int)
    /// Kelvin; clamped to 2900–7000 and sent in steps of 100.
    case temperature(Int)

    static let brightnessRange = 0...100
    static let temperatureRange = 2900...7000
    static let temperatureStep = 100

    fileprivate var id: UInt8 {
        switch self {
        case .brightness: 0x82
        case .temperature: 0x83
        }
    }

    fileprivate var value: UInt8 {
        switch self {
        case .brightness(let percent):
            UInt8(percent.clamped(to: Self.brightnessRange))
        case .temperature(let kelvin):
            UInt8(Self.steppedKelvin(kelvin) / 100)
        }
    }

    /// The nearest temperature the light can show.
    static func steppedKelvin(_ kelvin: Int) -> Int {
        (kelvin.clamped(to: temperatureRange) + temperatureStep / 2) / temperatureStep * temperatureStep
    }
}

/// Which lights listen. The raw value is the byte sent, and what's saved.
enum KeyLightChannel: RawRepresentable, Hashable, CaseIterable, Sendable {
    case all
    /// One channel, 1–10.
    case one(Int)

    static let numbers = 1...10
    static let allCases = [.all] + numbers.map(Self.one)

    /// `nil` for a channel the light doesn't have, including 0.
    init?(rawValue: Int) {
        if rawValue == 0x58 {
            self = .all
        } else if Self.numbers.contains(rawValue) {
            self = .one(rawValue)
        } else {
            return nil
        }
    }

    var rawValue: Int {
        switch self {
        case .all: 0x58
        case .one(let number): number.clamped(to: Self.numbers)
        }
    }
}

/// The report's ID, which is also its first byte.
let keyLightReportID: UInt8 = 0xBA

/// The 64-byte HID report that has the dongle radio `command` to `channel`.
/// The layout is in `docs/plans/phase-8-brief.md`, section 4.
func keyLightReport(for command: KeyLightCommand, channel: KeyLightChannel) -> [UInt8] {
    var radio: [UInt8] = [0x77, UInt8(channel.rawValue), 1, command.id, command.value]
    radio.append(radio.reduce(0, &+))
    let bytes = [keyLightReportID, 0x70, UInt8(radio.count + 4), 0, 0, 0, 0] + radio
    return bytes + [UInt8](repeating: 0, count: 64 - bytes.count)
}

extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
