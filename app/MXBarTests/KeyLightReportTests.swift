import Testing

struct KeyLightReportTests {
    /// Reports checked on the real light, to every channel.
    @Test(arguments: [
        (KeyLightCommand.brightness(10), [0x82, 0x0A, 0x5C] as [UInt8]),
        (.brightness(50), [0x82, 0x32, 0x84]),
        (.brightness(0), [0x82, 0x00, 0x52]),
        (.temperature(3200), [0x83, 0x20, 0x73]),
        (.temperature(5500), [0x83, 0x37, 0x8A]),
    ])
    func matchesTheKnownReports(command: KeyLightCommand, tail: [UInt8]) {
        let bytes = keyLightReport(for: command, channel: .all)
        let head: [UInt8] = [0xBA, 0x70, 0x0A, 0, 0, 0, 0, 0x77, 0x58, 0x01]
        #expect(Array(bytes.prefix(13)) == head + tail)
        #expect(bytes.count == 64)
        #expect(bytes.dropFirst(13).allSatisfy { $0 == 0 })
    }

    @Test func aSingleChannelIsSentAndCountedInTheChecksum() throws {
        let channel = try #require(KeyLightChannel(rawValue: 3))
        let bytes = keyLightReport(for: .brightness(10), channel: channel)
        #expect(bytes[8] == 3)
        // 77 + 03 + 01 + 82 + 0A
        #expect(bytes[12] == 0x07)
    }

    @Test func valuesOutsideTheLightsRangeAreClamped() {
        func value(_ command: KeyLightCommand) -> UInt8 {
            keyLightReport(for: command, channel: .all)[11]
        }
        #expect(value(.brightness(-5)) == 0)
        #expect(value(.brightness(140)) == 100)
        #expect(value(.temperature(1000)) == 29)
        #expect(value(.temperature(9000)) == 70)
    }

    @Test func temperaturesRoundToTheNearestHundredKelvin() {
        #expect(keyLightReport(for: .temperature(4349), channel: .all)[11] == 43)
        #expect(keyLightReport(for: .temperature(4350), channel: .all)[11] == 44)
    }

    @Test func channelsSurviveBeingStored() {
        for channel in KeyLightChannel.allCases {
            #expect(KeyLightChannel(rawValue: channel.rawValue) == channel)
        }
        #expect(KeyLightChannel.allCases.count == 11)
    }

    /// The light ignores channel 0, so it can't be made.
    @Test(arguments: [-1, 0, 11, 0x59])
    func channelsTheLightDoesNotHaveAreRefused(raw: Int) {
        #expect(KeyLightChannel(rawValue: raw) == nil)
    }
}
